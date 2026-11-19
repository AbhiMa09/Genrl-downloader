use anyhow::Result;
use genrl_core::clock::{Clock, SystemClock};
use genrl_core::questions::{Choice, OpenQuestion, QuestionStore};
use genrl_core::EventLog;
use std::path::Path;

use super::common::open_db;

fn resolve_question_title(db: &genrl_core::db::Db, q: &OpenQuestion) -> String {
    if let Some(id) = q.mal_id {
        if let Ok(t) = db.with(|c| {
            Ok(
                c.query_row("SELECT title FROM shows WHERE mal_id = ?1", [id], |r| {
                    r.get(0)
                })?,
            )
        }) {
            return t;
        }
    }
    if let Some(jid) = q.job_id {
        if let Ok(res) = db.with(|c| {
            if let Ok((t, s, e)) = c.query_row(
                "SELECT m.title, j.season, j.episode FROM jobs j JOIN media m ON j.media_id = m.id WHERE j.id = ?1",
                [jid],
                |r| {
                    Ok((
                        r.get::<_, String>(0)?,
                        r.get::<_, Option<i64>>(1)?,
                        r.get::<_, Option<i64>>(2)?,
                    ))
                },
            ) {
                return Ok(match (s, e) {
                    (Some(s), Some(e)) => format!("{t} (S{s:02}E{e:02})"),
                    (Some(s), None) => format!("{t} (Season {s})"),
                    _ => t,
                });
            }
            Ok(c.query_row(
                "SELECT s.title, e.number FROM jobs j JOIN episodes e ON j.episode_id = e.id JOIN shows s ON e.mal_id = s.mal_id WHERE j.id = ?1",
                [jid],
                |r| Ok(format!("{} (Ep {})", r.get::<_, String>(0)?, r.get::<_, f64>(1)?)),
            )?)
        }) {
            return res;
        }
    }
    "System Notification".to_string()
}

pub fn inbox_cmd(data_dir: &Path, json: bool) -> Result<()> {
    let db = open_db(data_dir)?;
    let questions = QuestionStore::open(&db, SystemClock.now())?;
    if json {
        let items: Vec<serde_json::Value> = questions
            .into_iter()
            .map(|q| {
                let show_title = resolve_question_title(&db, &q);
                serde_json::json!({
                    "id": q.id,
                    "job_id": q.job_id,
                    "mal_id": q.mal_id,
                    "show_title": show_title,
                    "kind": q.kind().as_str(),
                    "payload": q.payload,
                    "created_at": q.created_at,
                    "expires_at": q.expires_at,
                })
            })
            .collect();
        println!("{}", serde_json::to_string_pretty(&items)?);
    } else {
        println!("Action Inbox ({} open questions):", questions.len());
        for q in questions {
            println!("  #{} [{}] (job {:?})", q.id, q.kind().as_str(), q.job_id);
        }
    }
    Ok(())
}

pub fn answer_cmd(data_dir: &Path, id: i64, choice_str: &str, always: bool) -> Result<()> {
    let db = open_db(data_dir)?;
    let choice = match choice_str.to_lowercase().as_str() {
        "keep" => Choice::Keep,
        "replace" => Choice::Replace,
        "keep_both" => Choice::KeepBoth,
        "download" => Choice::Download,
        "wait" => Choice::Wait,
        "pick_another" => Choice::PickAnother,
        "batch" => Choice::Batch,
        "wait_for_singles" => Choice::WaitForSingles,
        "pause" => Choice::Pause,
        "change_folder" => Choice::ChangeFolder,
        "retry_later" => Choice::RetryLater,
        "manual_search" => Choice::ManualSearch,
        "skip_episode" => Choice::SkipEpisode,
        "search_again" => Choice::SearchAgain,
        "none_of_these" => Choice::NoneOfThese,
        "wrong_release" | "wrong" => Choice::WrongRelease,
        "download_again" => Choice::DownloadAgain,
        "resume" => Choice::Resume,
        "skip_show" | "skip" => Choice::SkipShow,
        other => {
            let clean = other.strip_prefix("range:").unwrap_or(other);
            if let Some((f_str, l_str)) = clean.split_once('-').or_else(|| clean.split_once("..")) {
                if let (Ok(first_ep), Ok(last_ep)) =
                    (f_str.trim().parse::<u32>(), l_str.trim().parse::<u32>())
                {
                    Choice::SeasonRange { first_ep, last_ep }
                } else {
                    Choice::Alias {
                        name: choice_str.to_string(),
                    }
                }
            } else if other.len() == 40 && other.chars().all(|c| c.is_ascii_hexdigit()) {
                Choice::UseThis {
                    info_hash: other.to_string(),
                }
            } else {
                Choice::Alias {
                    name: choice_str.to_string(),
                }
            }
        }
    };
    let q =
        QuestionStore::get(&db, id)?.ok_or_else(|| anyhow::anyhow!("question #{id} not found"))?;
    let ans = genrl_core::questions::Answer { choice, always };
    let clock = SystemClock;
    genrl_core::worker::apply_answer(&db, &clock, &q, &ans)?;
    QuestionStore::answer(&db, id, &ans)?;
    let log = EventLog::new(db);
    log.info(
        None,
        None,
        format!("answered question #{id} with choice '{choice_str}' (always: {always})"),
    )?;
    println!("Answered question #{id}");
    Ok(())
}
