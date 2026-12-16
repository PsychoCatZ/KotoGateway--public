BEGIN;

CREATE TABLE IF NOT EXISTS telegram_source (
    singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
    bot_id bigint NOT NULL CHECK (bot_id > 0),
    chat_id bigint NOT NULL CHECK (chat_id > 0),
    sender_id bigint NOT NULL CHECK (sender_id > 0)
);

CREATE TABLE IF NOT EXISTS telegram_inbox (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    bot_id bigint NOT NULL,
    update_id bigint NOT NULL,
    payload jsonb NOT NULL,
    received_at timestamptz NOT NULL DEFAULT now(),
    status text NOT NULL DEFAULT 'pending',
    UNIQUE (bot_id, update_id)
);

COMMIT;
