CREATE INDEX disputes_original_ledger_idx ON public.disputes(original_ledger_id);
CREATE INDEX disputes_resolved_by_idx ON public.disputes(resolved_by);
CREATE INDEX disputes_submitted_by_idx ON public.disputes(submitted_by);
