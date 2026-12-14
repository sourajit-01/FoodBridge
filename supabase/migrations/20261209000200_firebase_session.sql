-- Restricted account lookup used only by the Firebase token exchange.
begin;
create function public.fb_lookup_firebase_account(synthetic_email text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(u.raw_app_meta_data->>'foodbridge_firebase','unlinked')
  from auth.users u where u.email = synthetic_email;
$$;
revoke all on function public.fb_lookup_firebase_account(text) from public, anon, authenticated;
grant execute on function public.fb_lookup_firebase_account(text) to service_role;
commit;
