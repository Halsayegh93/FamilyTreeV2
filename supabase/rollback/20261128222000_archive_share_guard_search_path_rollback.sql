-- التراجع عن 20261128222000_archive_share_guard_search_path — الحي كان بلا proconfig.
alter function public.trg_family_archive_allow_share_guard() reset search_path;
