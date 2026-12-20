BEGIN;

ALTER TABLE zones ADD COLUMN default_minutes INTEGER NOT NULL DEFAULT 5;
UPDATE zones SET default_minutes = MIN(default_minutes, max_minutes);

COMMIT;
