-- تراجع 20261201110000_admin_request_flood_guard
drop trigger if exists trg_zzzz_admin_request_flood_guard on public.admin_requests;
drop function if exists private.admin_request_flood_guard();
drop index if exists public.admin_request_events_actor_sent_idx;
