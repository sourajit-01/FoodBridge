create function public.fb_push_retry(nid uuid) returns void language sql security definer set search_path='' as $$
 update public.notifications set push_at=null where id=nid and created_at>now()-interval '24 hours'
$$;
revoke all on function public.fb_push_retry(uuid) from public,anon,authenticated;
grant execute on function public.fb_push_retry(uuid) to service_role;

create function public.fb_prepare_deletion(account_id uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
 perform 1 from public.profiles where id=account_id for update;
 update public.food_donations set stage='cancelled' where account_id in(donor_id,receiver_id,volunteer_id)
  and stage in ('draft','available','requested','accepted','assigned','pickup');
 update public.food_donations set address='Removed',contact='Removed',instructions='',geo=null,
  area='Removed',handling='' where donor_id=account_id;
 delete from public.food_safety_reports where reporter_id=account_id;
 delete from public.reviews where user_id=account_id;
 delete from public.device_tokens where user_id=account_id;
end $$;
revoke all on function public.fb_prepare_deletion(uuid) from public,anon,authenticated;
grant execute on function public.fb_prepare_deletion(uuid) to service_role;
