use crate::error::{Error, Result};
use crate::jobs::{self, MoveOptions};
use crate::models::{Job, JobState};
use crate::qbit;
use crate::settings::Settings;

use super::engine::Engine;
use super::types::{SizeGate, CATEGORY};

impl Engine {
    pub(crate) async fn add_step(&self, job: &Job) -> Result<JobState> {
        let context = self.context(job)?;
        let settings = Settings::load(&self.db)?;
        if let Some(existing) = self.already_downloaded_on_disk(job, &context, &settings)? {
            crate::events::EventLog::new(self.db.clone()).info(
                Some(job.id),
                Some(context.mal_id),
                format!("already downloaded at {existing}; skipping add"),
            )?;
            return jobs::transition(
                &self.db,
                self.clock.as_ref(),
                job.id,
                JobState::Done,
                "already downloaded on disk",
                &MoveOptions::default(),
            );
        }

        // Resources first: the design adds no torrent it cannot store.
        if let Some(reason) = self.blocking_reason(&settings) {
            return self.block(job, &reason);
        }

        let health = match qbit::ensure_running(&self.gate, &settings).await {
            Ok(health) => health,
            Err(err) if err.is_connection_failure() => {
                return self.block(job, &format!("qBittorrent is not reachable: {err}"));
            }
            Err(err) => {
                // One Inbox notice for an auth problem, not one per job.
                if matches!(err, Error::Auth { .. }) {
                    self.ensure_service_notice(context.mal_id, &err.to_string())?;
                }
                return self.block(job, &format!("qBittorrent is not usable: {err}"));
            }
        };

        let Some(torrent) = self.chosen_torrent(job)? else {
            return jobs::transition(
                &self.db,
                self.clock.as_ref(),
                job.id,
                JobState::Choose,
                "no chosen candidate; choosing again",
                &MoveOptions::default(),
            );
        };

        match self.confirm_large_download(job, context.mal_id, &torrent)? {
            SizeGate::Approved => {}
            SizeGate::WaitingOnSibling => {
                // One card per pack: come back once the sibling's is answered.
                jobs::reschedule(
                    &self.db,
                    self.clock.as_ref(),
                    job.id,
                    self.now() + 60,
                    "waiting on the size confirmation for the same torrent",
                )?;
                return Ok(job.state);
            }
            SizeGate::Ask => return Ok(JobState::NeedsInput),
        }

        let download_path = crate::locations::effective_download_dir(&settings);
        if !download_path.exists() {
            return self.block(
                job,
                &format!("download folder '{}' is missing", download_path.display()),
            );
        }
        let check = crate::locations::check_directory(&download_path.to_string_lossy(), false);
        if !check.writable {
            return self.block(
                job,
                &format!(
                    "download folder '{}' is not writable",
                    download_path.display()
                ),
            );
        }
        let floor_bytes = settings.disk_floor_gb.saturating_mul(1024 * 1024 * 1024);
        let torrent_bytes = torrent.size_bytes.max(0) as u64;
        let required_bytes = torrent_bytes.saturating_add(floor_bytes);
        if let Some(free) = self.disk.free_bytes(&download_path) {
            if free < required_bytes {
                return self.block(job, &format!(
                    "download folder '{}' has insufficient space: need {} bytes (torrent {} + floor {}), free {} bytes",
                    download_path.display(),
                    required_bytes,
                    torrent_bytes,
                    floor_bytes,
                    free
                ));
            }
        }

        let dl_save_path = download_path.display().to_string();
        if let Err(err) = self
            .add_torrent_to_qbit(job, &torrent, &dl_save_path, CATEGORY, &settings)
            .await
        {
            if err.is_transient() || err.is_connection_failure() {
                return self.block(job, &format!("qBittorrent refused the add: {err}"));
            }
            return self.fail_or_reschedule(job, &format!("add failed: {err}"));
        }

        let is_batch = self.is_proven_batch_release(&torrent.name);

        if is_batch {
            self.handle_batch_add(job, context.mal_id, &torrent)?;
        } else {
            self.handle_single_add(job, &torrent)?;
            self.enqueue_sibling_episodes_if_needed(job, context.mal_id)?;
        }

        crate::events::EventLog::new(self.db.clone()).info(
            Some(job.id),
            Some(context.mal_id),
            format!("added {} to qBittorrent {}", torrent.name, health.version),
        )?;

        jobs::transition(
            &self.db,
            self.clock.as_ref(),
            job.id,
            JobState::Monitor,
            &format!("added {}", torrent.name),
            &MoveOptions::default(),
        )
    }
}
