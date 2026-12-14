insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values
 ('donation-media','donation-media',false,5242880,array['image/jpeg','image/png','image/webp']),
 ('chat-media','chat-media',false,5242880,array['image/jpeg','image/png','image/webp']),
 ('verification-docs','verification-docs',false,5242880,array['image/jpeg','image/png','image/webp']);

create function public.fb_storage_access(bucket text, object_path text, writing boolean) returns boolean
language plpgsql stable security definer set search_path='' as $$
declare p public.profiles;
begin
 select * into p from public.profiles where id=auth.uid() and not suspended;
 if p.id is null or p.role is null then return false; end if;
 if writing then return object_path ~ ('^'||p.id::text||'/[0-9a-f-]{36}\.(jpg|jpeg|png|webp)$')
   and (bucket='donation-media' and p.role='donor' or bucket='chat-media' or bucket='verification-docs' and p.role in ('donor','ngo')); end if;
 if bucket not in ('donation-media','chat-media','verification-docs') then return false; end if;
 if object_path like p.id::text||'/%' then return true; end if;
 return case bucket
  when 'donation-media' then exists(select 1 from public.donation_images i join public.food_donations d on d.id=i.donation_id
    where i.path=object_path and fb_private.can_view(d,p))
  when 'chat-media' then exists(select 1 from public.messages m join public.conversation_members c on c.conversation_id=m.conversation_id
    where m.attachment=object_path and c.user_id=p.id)
  when 'verification-docs' then p.role='admin' and exists(select 1 from public.organization_verifications where document=object_path)
  else false end;
end $$;
revoke all on function public.fb_storage_access(text,text,boolean) from public,anon;
grant execute on function public.fb_storage_access(text,text,boolean) to authenticated;
create policy fb_media_insert on storage.objects for insert to authenticated with check (public.fb_storage_access(bucket_id,name,true));
create policy fb_media_read on storage.objects for select to authenticated using (public.fb_storage_access(bucket_id,name,false));

create function public.fb_housekeeping() returns void language plpgsql security definer set search_path='' as $$
begin
 update public.food_donations set stage='expired'
 where deadline<=now() and stage in ('available','requested','accepted','assigned','pickup');
 perform fb_private.notice(d.donor_id,d.id,'Pickup deadline approaching',d.title,'deadline:'||d.id||':donor')
 from public.food_donations d where d.stage in ('available','requested','accepted','assigned','pickup')
 and d.deadline between now() and now()+interval '45 minutes';
 perform fb_private.notice(d.volunteer_id,d.id,'Pickup deadline approaching',d.title,'deadline:'||d.id||':volunteer')
 from public.food_donations d where d.stage in ('assigned','pickup') and d.deadline between now() and now()+interval '45 minutes';
 delete from public.delivery_tracking where created_at<now()-interval '7 days';
 delete from public.app_events where created_at<now()-interval '1 day';
 delete from fb_private.rate_limits where bucket<floor(extract(epoch from now())/60)-60;
 delete from public.verification_codes where expires_at<now()-interval '7 days';
end $$;
revoke all on function public.fb_housekeeping() from public,anon,authenticated;
grant execute on function public.fb_housekeeping() to service_role;

create function public.fb_push_batch() returns jsonb language plpgsql security definer set search_path='' as $$
declare data jsonb;
begin
 with chosen as (
  select id from public.notifications where push_at is null and created_at>now()-interval '24 hours'
  order by created_at for update skip locked limit 100
 ), claimed as (
  update public.notifications n set push_at=now() from chosen c where n.id=c.id returning n.*
 )
 select jsonb_agg(jsonb_build_object('id',n.id,'title',n.title,'body',n.body,
  'tokens',coalesce((select jsonb_agg(t.token) from public.device_tokens t where t.user_id=n.user_id),'[]')))
 into data from claimed n join public.profiles p on p.id=n.user_id where p.push_enabled and not p.suspended;
 return coalesce(data,'[]');
end $$;
revoke all on function public.fb_push_batch() from public,anon,authenticated;
grant execute on function public.fb_push_batch() to service_role;
