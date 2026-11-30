-- Add cardio_minutes (minutes of cardio, from cardio_logs.duration_min) to the
-- objective_metric enum in its own migration, so the routines migration that uses it
-- runs in a separate transaction.
alter type public.objective_metric add value if not exists 'cardio_minutes';
