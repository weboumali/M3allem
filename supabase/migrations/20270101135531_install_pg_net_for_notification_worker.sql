-- Keep the hosted pg_net installation represented in source control.
-- This migration is intentionally idempotent: pg_net may already exist
-- in the target project from the original hosted installation.
create extension if not exists pg_net with schema extensions;
