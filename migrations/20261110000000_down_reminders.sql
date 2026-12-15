-- no-transaction
-- Down reminders: a setting, and their own `notification_log.event` value. That column has a
-- CHECK constraint, so the table is rebuilt (SQLite's documented procedure); nothing references it.
PRAGMA foreign_keys = OFF;

BEGIN;

-- Minutes between reminders while a monitor stays down; NULL: no reminder.
ALTER TABLE settings ADD COLUMN down_reminder_min INTEGER CHECK (down_reminder_min > 0);

CREATE TABLE notification_log_new (
    id         INTEGER PRIMARY KEY,
    channel_id INTEGER REFERENCES notification_channels(id) ON DELETE SET NULL,
    monitor_id INTEGER REFERENCES monitors(id) ON DELETE SET NULL,
    event      TEXT NOT NULL
               CHECK (event IN ('down', 'still_down', 'up', 'tls_expiring', 'degraded',
                                'latency_normal', 'test')),
    sent_at    INTEGER NOT NULL,
    ok         INTEGER NOT NULL,
    error      TEXT
);

INSERT INTO notification_log_new (id, channel_id, monitor_id, event, sent_at, ok, error)
SELECT id, channel_id, monitor_id, event, sent_at, ok, error
FROM notification_log;

DROP TABLE notification_log;
ALTER TABLE notification_log_new RENAME TO notification_log;
CREATE INDEX idx_notification_log_channel ON notification_log(channel_id);
CREATE INDEX idx_notification_log_monitor ON notification_log(monitor_id, sent_at);

COMMIT;

PRAGMA foreign_keys = ON;
