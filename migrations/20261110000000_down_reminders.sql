-- Minutes between reminders while a monitor stays down; NULL: no reminder.
ALTER TABLE settings ADD COLUMN down_reminder_min INTEGER CHECK (down_reminder_min > 0);
