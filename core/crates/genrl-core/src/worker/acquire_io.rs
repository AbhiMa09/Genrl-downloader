use super::{engine::Engine, types::ChosenTorrent};
use crate::error::{Error, Result};
use crate::models::Job;
use crate::rules::Rules;
use crate::settings::Settings;

impl Engine {
    pub(crate) async fn add_torrent_to_qbit(
        &self,
        job: &Job,
        torrent: &ChosenTorrent,
        save_path: &str,
        category: &str,
        settings: &Settings,
    ) -> Result<()> {
        let client = crate::qbit::Qbit::from_settings(settings)?;
        let tags: Vec<&str> = match job.media_kind.as_deref() {
            Some("movie") => vec!["genrl", "genrl:movie"],
            Some("series") => vec!["genrl", "genrl:series"],
            _ => vec![],
        };

        let is_torrent_url =
            torrent.magnet.starts_with("http://") || torrent.magnet.starts_with("https://");
        if is_torrent_url {
            let mut download_url = torrent.magnet.clone();
            if download_url.contains("[REDACTED]") || download_url.contains("%5BREDACTED%5D") {
                if let Ok(configs) = crate::indexer::config::IndexerConfig::load_all(&self.db) {
                    for indexer in configs {
                        if let Ok(idx_url) = reqwest::Url::parse(&indexer.base_url) {
                            if let Ok(dl_url) = reqwest::Url::parse(&download_url) {
                                if idx_url.host_str() == dl_url.host_str()
                                    && idx_url.port() == dl_url.port()
                                {
                                    let idx_base = idx_url.path().trim_end_matches("/api");
                                    if dl_url.path().starts_with(idx_base) {
                                        if let Some(key) =
                                            crate::indexer::config::load_api_key(&indexer.id)
                                        {
                                            download_url = download_url
                                                .replace("[REDACTED]", &key)
                                                .replace("%5BREDACTED%5D", &key);
                                            break;
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            if let Ok(cp) = reqwest::Client::builder()
                .redirect(reqwest::redirect::Policy::none())
                .timeout(std::time::Duration::from_secs(10))
                .build()
            {
                if let Ok(resp) = cp.get(&download_url).send().await {
                    if resp.status().is_redirection() {
                        if let Some(loc) = resp.headers().get(reqwest::header::LOCATION) {
                            if let Ok(loc_str) = loc.to_str() {
                                if loc_str.starts_with("magnet:") {
                                    return client
                                        .add_with_tags(
                                            &self.gate,
                                            &[loc_str.to_string()],
                                            Some(save_path),
                                            Some(category),
                                            &tags,
                                        )
                                        .await;
                                }
                            }
                        }
                    }
                }
            }
            let breaker_key = reqwest::Url::parse(&download_url)
                .ok()
                .and_then(|u| u.host_str().map(|h| format!("indexer:{h}")))
                .unwrap_or_else(|| "indexer:default".to_string());
            let fetched = match self.gate.get_keyed(&breaker_key, &download_url).await {
                Ok(f) => f,
                Err(err) => {
                    let redacted_url = crate::indexer::redact_secrets(&torrent.magnet);
                    let _ = self.db.with(|c| {
                        c.execute(
                            "UPDATE torrents SET magnet = ?1 WHERE magnet = ?2 OR info_hash = ?3",
                            rusqlite::params![redacted_url, torrent.magnet, torrent.info_hash],
                        )?;
                        Ok(())
                    });
                    let msg = crate::indexer::redact_secrets(&err.to_string());
                    let pfx = if err.is_transient() || err.is_connection_failure() {
                        "indexer download unreachable"
                    } else {
                        "failed downloading .torrent"
                    };
                    return Err(Error::Other(format!("{pfx}: {msg}")));
                }
            };

            if fetched.body.len() > crate::torrent::bencode::MAX_TORRENT_SIZE {
                return Err(Error::Other("torrent file exceeds 10 MB cap".into()));
            }

            let torrent_info = crate::torrent::bencode::parse_torrent_info_hash(&fetched.body)?;
            let computed_hash = &torrent_info.info_hash;

            let redacted_url = crate::indexer::redact_secrets(&torrent.magnet);
            self.db.with(|c| {
                c.execute(
                    "UPDATE torrents SET info_hash = ?1, magnet = ?2 WHERE info_hash = ?3 OR magnet = ?4",
                    rusqlite::params![computed_hash, redacted_url, torrent.info_hash, torrent.magnet],
                )?;
                Ok(())
            })?;

            let sanitized = crate::library::layout::sanitize_component(&torrent.name)
                .unwrap_or_else(|_| "download".to_string());
            let filename = format!("{sanitized}.torrent");
            client
                .add_torrent_file(
                    &self.gate,
                    &fetched.body,
                    &filename,
                    Some(save_path),
                    Some(category),
                    &tags,
                )
                .await?;
        } else {
            client
                .add_with_tags(
                    &self.gate,
                    std::slice::from_ref(&torrent.magnet),
                    Some(save_path),
                    Some(category),
                    &tags,
                )
                .await?;
        }
        Ok(())
    }

    pub(crate) fn job_search_queries(
        &self,
        job: &Job,
        context: &super::types::JobContext,
        settings: &Settings,
    ) -> Result<(crate::matching::TargetInputs, Vec<String>)> {
        let is_movie = job.media_kind.as_deref() == Some("movie");
        let is_series = job.media_kind.as_deref() == Some("series");
        if is_movie || is_series {
            let (title, year) = match job.media_id {
                Some(id) => self.db.with(|c| {
                    Ok(
                        c.query_row("SELECT title, year FROM media WHERE id = ?1", [id], |r| {
                            Ok((r.get(0)?, r.get(1)?))
                        })?,
                    )
                })?,
                None => (context.title.clone(), None),
            };
            if is_series {
                let s = job.season.unwrap_or(1);
                let queries = match job.episode {
                    Some(ep) => vec![
                        format!("{title} S{s:02}E{ep:02}"),
                        format!("{title} S{s}E{ep}"),
                    ],
                    None => vec![
                        format!("{title} Season {s} Complete"),
                        format!("{title} Batch"),
                    ],
                };
                return Ok((
                    crate::matching::TargetInputs::for_series(&title, year),
                    queries,
                ));
            }
            Ok((
                crate::matching::TargetInputs::for_movie(&title, year),
                vec![title],
            ))
        } else {
            let inputs = crate::matching::TargetInputs::load(&self.db, context.mal_id)?;
            let rules = Rules::for_show(&self.db, context.mal_id)?;
            let is_pack_grab = self.is_pack_grab(context.mal_id, settings)?;
            let mut search_names = inputs.names.clone();
            if is_pack_grab {
                search_names = inputs
                    .names
                    .iter()
                    .flat_map(|n| [n.clone(), format!("{n} batch"), format!("{n} complete")])
                    .collect();
            } else if inputs.fully_aired && rules.prefer_batch_when_finished {
                let mut batch_queries: Vec<String> = inputs
                    .names
                    .iter()
                    .flat_map(|n| {
                        [
                            format!("{n} Batch"),
                            format!("{n} Season {}", inputs.season),
                        ]
                    })
                    .collect();
                batch_queries.extend(search_names);
                search_names = batch_queries;
            } else {
                let ep = context.number as i64;
                search_names = inputs
                    .names
                    .iter()
                    .flat_map(|n| {
                        [
                            format!("{n} - {ep}"),
                            format!("{n} {ep}"),
                            format!("{n} - {:02}", ep),
                            format!("{n} {:02}", ep),
                        ]
                    })
                    .collect();
            }
            Ok((inputs, search_names))
        }
    }

    pub(crate) fn choose_inputs(
        &self,
        job: &Job,
        context: &super::types::JobContext,
    ) -> Result<(
        crate::matching::TargetInputs,
        Vec<crate::score::Candidate>,
        Rules,
    )> {
        let is_movie = job.media_kind.as_deref() == Some("movie");
        let is_series = job.media_kind.as_deref() == Some("series");
        if is_movie || is_series {
            let (title, year) = if let Some(media_id) = job.media_id {
                self.db.with(|c| {
                    Ok(c.query_row(
                        "SELECT title, year FROM media WHERE id = ?1",
                        [media_id],
                        |r| Ok((r.get::<_, String>(0)?, r.get::<_, Option<i64>>(1)?)),
                    )?)
                })?
            } else {
                (context.title.clone(), None)
            };
            let inputs = if is_series {
                crate::matching::TargetInputs::for_series(&title, year)
            } else {
                crate::matching::TargetInputs::for_movie(&title, year)
            };
            Ok((inputs, self.candidate_rows(0)?, Rules::default()))
        } else {
            Ok((
                crate::matching::TargetInputs::load(&self.db, context.mal_id)?,
                self.candidate_rows(context.mal_id)?,
                Rules::for_show(&self.db, context.mal_id)?,
            ))
        }
    }
}
