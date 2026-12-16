BEGIN;

ALTER TABLE telegram_inbox ADD COLUMN IF NOT EXISTS web_content jsonb;

COMMIT;
