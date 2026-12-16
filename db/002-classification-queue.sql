BEGIN;

ALTER TABLE telegram_inbox
    ADD COLUMN IF NOT EXISTS attempts integer NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS next_attempt_at timestamptz NOT NULL DEFAULT now(),
    ADD COLUMN IF NOT EXISTS lease_until timestamptz,
    ADD COLUMN IF NOT EXISTS classification jsonb,
    ADD COLUMN IF NOT EXISTS review_reason text;

CREATE INDEX IF NOT EXISTS telegram_inbox_pending_idx
    ON telegram_inbox (next_attempt_at, id) WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS telegram_inbox_processing_idx
    ON telegram_inbox (lease_until) WHERE status = 'processing';

COMMIT;
