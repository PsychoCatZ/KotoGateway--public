BEGIN;

ALTER TABLE telegram_inbox
    ADD COLUMN IF NOT EXISTS transcript text,
    ADD COLUMN IF NOT EXISTS transcription_attempts integer NOT NULL DEFAULT 0;

CREATE INDEX IF NOT EXISTS telegram_inbox_voice_pending_idx
    ON telegram_inbox (next_attempt_at, id) WHERE status = 'pending_transcription';
CREATE INDEX IF NOT EXISTS telegram_inbox_voice_processing_idx
    ON telegram_inbox (lease_until) WHERE status = 'transcribing';

COMMIT;
