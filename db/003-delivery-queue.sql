BEGIN;

CREATE TABLE IF NOT EXISTS telegram_delivery (
    inbox_id bigint NOT NULL REFERENCES telegram_inbox(id) ON DELETE CASCADE,
    kind text NOT NULL CHECK (kind IN ('export', 'reply')),
    status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'processing', 'done', 'failed')),
    attempts integer NOT NULL DEFAULT 0,
    next_attempt_at timestamptz NOT NULL DEFAULT now(),
    lease_until timestamptz,
    detail text,
    telegram_message_id bigint,
    PRIMARY KEY (inbox_id, kind)
);

CREATE INDEX IF NOT EXISTS telegram_delivery_ready_idx
    ON telegram_delivery (kind, status, next_attempt_at, inbox_id)
    WHERE status IN ('pending', 'processing');

CREATE OR REPLACE FUNCTION queue_telegram_delivery()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.status IN ('classified', 'needs_review') THEN
        INSERT INTO telegram_delivery (inbox_id, kind)
        VALUES (NEW.id, 'export'), (NEW.id, 'reply')
        ON CONFLICT DO NOTHING;
    END IF;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER telegram_inbox_queue_delivery
AFTER INSERT OR UPDATE OF status ON telegram_inbox
FOR EACH ROW EXECUTE FUNCTION queue_telegram_delivery();

INSERT INTO telegram_delivery (inbox_id, kind)
SELECT id, kind
FROM telegram_inbox CROSS JOIN (VALUES ('export'), ('reply')) AS kinds(kind)
WHERE status IN ('classified', 'needs_review')
ON CONFLICT DO NOTHING;

COMMIT;
