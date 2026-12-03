use rusqlite::OptionalExtension;
use serde::{Deserialize, Serialize};

use crate::clock::Clock;
use crate::db::Db;
use crate::error::{Error, Result};
use crate::events::EventLog;
use crate::http::{Gate, GetOptions, Service};
use crate::models::ListStatus;
use crate::settings::{self, Settings};

use super::client::MalClient;
use super::token::TokenStore;

#[derive(Debug, Clone, Default)]
pub struct MalListUpdate {
    pub status: Option<ListStatus>,
    pub watched_episodes: Option<i64>,
    pub score: Option<i64>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct MalUpdateResult {
    pub mal_id: i64,
    pub status: String,
    pub watched_episodes: i64,
    pub score: i64,
    pub synced_to_mal: bool,
    pub mal_error: Option<String>,
}

#[derive(Debug, Deserialize)]
struct MalPatchResponse {
    #[serde(default)]
    status: Option<String>,
    #[serde(default)]
    score: Option<i64>,
    #[serde(default)]
    num_episodes_watched: Option<i64>,
}

impl<'a> MalClient<'a> {
    /// Update a show's status, watched episode count, and/or score on MAL.
    pub async fn patch_list_status(
        &self,
        mal_id: i64,
        update: &MalListUpdate,
    ) -> Result<(Option<String>, Option<i64>, Option<i64>)> {
        let mut form: Vec<(String, String)> = Vec::new();
        if let Some(status) = update.status {
            form.push(("status".to_string(), status.as_str().to_string()));
        }
        if let Some(watched) = update.watched_episodes {
            form.push((
                "num_watched_episodes".to_string(),
                watched.max(0).to_string(),
            ));
        }
        if let Some(score) = update.score {
            form.push(("score".to_string(), score.clamp(0, 10).to_string()));
        }
        if form.is_empty() {
            return Err(Error::Other(
                "at least one of status, watched_episodes, or score must be provided".into(),
            ));
        }

        let token = self.access_token().await?;
        let url = format!("{}/anime/{mal_id}/my_list_status", self.base());
        let opts = GetOptions {
            headers: vec![("Authorization".to_string(), format!("Bearer {token}"))],
            ..Default::default()
        };
        let fetched = self
            .gate
            .patch_form(Service::Mal, &url, &form, &opts)
            .await?;
        let parsed: MalPatchResponse = fetched.json()?;
        Ok((parsed.status, parsed.num_episodes_watched, parsed.score))
    }
}

/// Persist status, watched count, and/or rating in `mal_entries`, and sync to
/// MAL when an OAuth refresh token is available.
pub async fn mal_update_entry(
    db: &Db,
    gate: &Gate,
    settings: &Settings,
    store: &dyn TokenStore,
    clock: &dyn Clock,
    mal_id: i64,
    update: MalListUpdate,
) -> Result<MalUpdateResult> {
    if update.status.is_none() && update.watched_episodes.is_none() && update.score.is_none() {
        return Err(Error::Other(
            "at least one of status, watched_episodes, or score must be provided".into(),
        ));
    }

    let (old_status, old_watched, old_score) = db.with(|c| {
        let exists: bool = c
            .query_row("SELECT 1 FROM shows WHERE mal_id = ?1", [mal_id], |_| {
                Ok(true)
            })
            .optional()?
            .unwrap_or(false);
        if !exists {
            return Err(Error::NotFound(format!("show #{mal_id} not found")));
        }

        let existing: Option<(String, i64, Option<i64>)> = c
            .query_row(
                "SELECT list_status, watched_count, score FROM mal_entries WHERE mal_id = ?1",
                [mal_id],
                |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?)),
            )
            .optional()?;
        Ok(match existing {
            Some((st, w, sc)) => (st, w.max(0), sc.unwrap_or(0)),
            None => ("plan_to_watch".to_string(), 0, 0),
        })
    })?;

    let mut next_status = update
        .status
        .map(|s| s.as_str().to_string())
        .unwrap_or(old_status);
    let mut next_watched = update
        .watched_episodes
        .map(|w| w.max(0))
        .unwrap_or(old_watched);
    let mut next_score = update.score.map(|s| s.clamp(0, 10)).unwrap_or(old_score);

    let mut synced_to_mal = false;
    let mut mal_error: Option<String> = None;

    if store.refresh_token().ok().flatten().is_some() {
        let client = MalClient::new(gate, settings.clone(), store, clock);
        match client.patch_list_status(mal_id, &update).await {
            Ok((st, w, sc)) => {
                if let Some(st) = st {
                    next_status = st;
                }
                if let Some(w) = w {
                    next_watched = w.max(0);
                }
                if let Some(sc) = sc {
                    next_score = sc.clamp(0, 10);
                }
                synced_to_mal = true;
            }
            Err(err) => {
                let msg = err.to_string();
                tracing::warn!("MAL list update failed for #{mal_id}: {msg}");
                let _ = EventLog::new(db.clone()).warn(
                    None,
                    Some(mal_id),
                    format!("MAL update failed (saved locally): {msg}"),
                );
                mal_error = Some(msg);
            }
        }
    } else {
        mal_error = Some("MAL account not connected via OAuth".to_string());
    }

    let now = clock.now();
    db.with(|c| {
        c.execute(
            "INSERT INTO mal_entries (mal_id, list_status, watched_count, score, updated_at, source)
             VALUES (?1, ?2, ?3, ?4, ?5, 'mal')
             ON CONFLICT(mal_id) DO UPDATE SET
                 list_status = excluded.list_status,
                 watched_count = excluded.watched_count,
                 score = excluded.score,
                 updated_at = excluded.updated_at",
            rusqlite::params![mal_id, next_status, next_watched, next_score, now],
        )?;

        let total_eps: i64 = c
            .query_row(
                "SELECT COALESCE(total_episodes, 0) FROM shows WHERE mal_id = ?1",
                [mal_id],
                |r| r.get(0),
            )
            .unwrap_or(0);
        let finished = matches!(next_status.as_str(), "completed" | "dropped" | "on_hold")
            || (total_eps > 0 && next_watched >= total_eps);
        if finished {
            c.execute(
                "UPDATE jobs
                 SET state = 'failed',
                     last_error = 'Cancelled: show marked finished or paused'
                 WHERE episode_id IN (SELECT id FROM episodes WHERE mal_id = ?1)
                   AND state IN ('queued', 'search', 'choose', 'wait_seeds')",
                [mal_id],
            )?;
            c.execute(
                "UPDATE episodes SET state = 'missing'
                 WHERE mal_id = ?1 AND state = 'queued'",
                [mal_id],
            )?;
        }
        Ok(())
    })?;
    let _ = settings::write_state_now(db, "shows_changed_at");

    Ok(MalUpdateResult {
        mal_id,
        status: next_status,
        watched_episodes: next_watched,
        score: next_score,
        synced_to_mal,
        mal_error,
    })
}
