create function fb_private.emit(target uuid, event text) returns void language sql set search_path='' as $$
 insert into public.app_events(user_id,kind) select target,event where target is not null
$$;
create function fb_private.notice(target uuid, donation uuid, title text, body text, dedupe text default null)
returns void language plpgsql set search_path='' as $$
begin
 if target is null then return; end if;
 insert into public.notifications(user_id,donation_id,title,body,dedupe_key) values(target,donation,title,body,dedupe) on conflict(dedupe_key) do nothing;
 if found then perform fb_private.emit(target,'notification'); end if;
end $$;

create function fb_private.pair(did uuid, a uuid, b uuid) returns void language plpgsql set search_path='' as $$
declare cid uuid;
begin
 if a is null or b is null or a=b then return; end if;
 insert into public.conversations(donation_id,member_a,member_b) values(did,least(a,b),greatest(a,b))
 on conflict(donation_id,member_a,member_b) do nothing returning id into cid;
 if cid is not null then
  insert into public.conversation_members(conversation_id,user_id) values(cid,a),(cid,b);
  perform fb_private.emit(a,'chat'); perform fb_private.emit(b,'chat');
 end if;
end $$;

create function fb_private.record_stage() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='UPDATE' and new.stage=old.stage then return new; end if;
 if tg_op='UPDATE' and not (
  old.stage='draft' and new.stage in ('available','cancelled') or
  old.stage='available' and new.stage in ('requested','cancelled','expired') or
  old.stage='requested' and new.stage in ('available','accepted','cancelled','expired') or
  old.stage='accepted' and new.stage in ('assigned','cancelled','expired') or
  old.stage='assigned' and new.stage in ('pickup','cancelled','expired') or
  old.stage='pickup' and new.stage in ('picked','cancelled','expired') or
  old.stage='picked' and new.stage='transit' or old.stage='transit' and new.stage='delivered'
  or old.stage='delivered' and new.stage='completed') then raise exception 'This status change is unavailable.'; end if;
 insert into public.donation_status_history(donation_id,stage,actor_id,created_at) values(new.id,new.stage,auth.uid(),clock_timestamp());
 if new.stage in ('expired','cancelled') then
  update public.donation_requests set status=case when new.stage='expired' then 'expired' else 'cancelled' end
   where donation_id=new.id and status in ('pending','accepted');
  update public.volunteer_assignments set sharing=false where donation_id=new.id;
 end if;
 if new.stage='completed' then
  update public.volunteer_assignments set sharing=false where donation_id=new.id;
  insert into public.user_achievements(user_id,achievement_id)
   select p.id,a.id from public.profiles p cross join public.achievements a
   where p.id in(new.donor_id,new.receiver_id,new.volunteer_id) and (a.role is null or a.role=p.role)
   and a.threshold<=(select count(*) from public.food_donations f where f.stage='completed' and p.id in(f.donor_id,f.receiver_id,f.volunteer_id))
   on conflict(user_id,achievement_id) do nothing;
 end if;
 if new.stage='available' and new.geo is not null then
  perform fb_private.notice(n.owner_id,new.id,'Food nearby',new.title,'nearby:'||new.id||':'||n.owner_id)
   from public.organizations n join public.profiles p on p.id=n.owner_id
   where n.verified and p.role='ngo' and not p.suspended and extensions.st_dwithin(n.geo,new.geo,10000)
   order by n.geo operator(extensions.<->) new.geo limit 100;
 end if;
 perform fb_private.notice(x,new.id,'Donation update',new.title||' · '||replace(new.stage::text,'_',' '))
 from (select distinct unnest(array[new.donor_id,new.receiver_id,new.volunteer_id]) x) participants
 where x is not null;
 return new;
end $$;
create trigger record_stage after insert or update of stage on public.food_donations for each row execute function fb_private.record_stage();

create function fb_private.owned_object(bucket text, object_path text, owner_id uuid) returns boolean
language sql stable set search_path='' as $$
 select object_path like owner_id::text||'/%' and exists(select 1 from storage.objects where bucket_id=bucket and name=object_path)
$$;

create function public.fb_write(p_action text,p_args jsonb default '{}') returns jsonb
language plpgsql security definer set search_path='' as $$
declare p public.profiles:=fb_private.person(); d public.food_donations; org public.organizations;
 did uuid; cid uuid; req public.donation_requests; job public.volunteer_assignments; v public.verification_codes;
 code text; purpose text; next_stage public.fb_stage; amount numeric; pt extensions.geography;
 item text; position int:=0; hits int; peer uuid; object_path text; status_value text; audit_id uuid;
begin
 if p_action not in ('setup','profile','preferences','register_device','remove_device') and p.role is null then
  raise exception 'Finish setting up your profile first.';
 end if;
 insert into fb_private.rate_limits(user_id,action,bucket,hits)
 values(p.id,'writes',floor(extract(epoch from clock_timestamp())/60),1)
 on conflict(user_id,action,bucket) do update set hits=fb_private.rate_limits.hits+1 returning rate_limits.hits into hits;
 if hits>120 then raise exception 'Too many updates. Try again in a minute.'; end if;
 if p_action in ('admin_review','admin_suspend','admin_report') then
  if p.role is distinct from 'admin' then raise exception 'Administrator access required.'; end if;
  audit_id:=(p_args->>'id')::uuid;
  case p_action
   when 'admin_review' then
    status_value:=case when p_args->>'decision'='approve' then 'approved' when p_args->>'decision'='reject' then 'rejected' end;
    if status_value is null then raise exception 'Choose a verification decision.'; end if;
    update public.organization_verifications set status=status_value,note=left(trim(coalesce(p_args->>'note','')),500),reviewed_by=p.id
    where id=audit_id and status='pending' returning organization_id into cid;
    if cid is null then raise exception 'This review is no longer pending.'; end if;
    update public.organizations set verified=status_value='approved' where id=cid returning owner_id into peer;
    perform fb_private.notice(peer,null,'Organization verification','Your application was '||status_value||'.');
   when 'admin_suspend' then
    update public.profiles set suspended=(p_args->>'suspended')::boolean
    where id=audit_id and role is distinct from 'admin';
    if not found then raise exception 'This account cannot be changed.'; end if;
    perform fb_private.emit(audit_id,'account');
   when 'admin_report' then
    update public.food_safety_reports set status='resolved',resolution=left(trim(coalesce(p_args->>'note','')),1000)
    where id=audit_id and status='open' and length(trim(coalesce(p_args->>'note','')))>=5;
    if not found then raise exception 'Add a resolution for an open report.'; end if;
  end case;
  insert into public.audit_logs(actor_id,action,target_id,detail) values(p.id,p_action,audit_id,p_args-'id');
  return '{"ok":true}';
 end if;
 case p_action
 when 'setup', 'profile' then
  if length(trim(coalesce(p_args->>'name',''))) not between 2 and 100 or
    length(trim(coalesce(p_args->>'area',''))) not between 2 and 100 then raise exception 'Enter a name and city or neighborhood.'; end if;
  if p_action='setup' and (p.role is not null or coalesce(p_args->>'role','') not in ('donor','ngo','volunteer')) then
   raise exception 'Select a valid account role.'; end if;
  update public.profiles set name=trim(p_args->>'name'),area=trim(p_args->>'area'),
   role=case when p_action='setup' then (p_args->>'role')::public.fb_role else role end where id=p.id;
 when 'organization' then
  if p.role not in ('donor','ngo') then raise exception 'This profile cannot register an organization.'; end if;
  if length(trim(coalesce(p_args->>'name',''))) not between 2 and 100 or length(trim(coalesce(p_args->>'area',''))) not between 2 and 100
    or length(trim(coalesce(p_args->>'address',''))) not between 3 and 300 then raise exception 'Enter the organization name, area and address.'; end if;
  object_path:=p_args->>'document';
  if not coalesce(fb_private.owned_object('verification-docs',object_path,p.id),false) then raise exception 'Upload a verification document.'; end if;
  insert into public.organizations(owner_id,name,area,address,capacity,demand,category,vegetarian_only,geo)
   values(p.id,trim(p_args->>'name'),trim(p_args->>'area'),trim(p_args->>'address'),
    coalesce((p_args->>'capacity')::numeric,0),coalesce((p_args->>'demand')::numeric,0),
    coalesce(left(p_args->>'category',40),''),coalesce((p_args->>'vegetarian_only')::boolean,false),fb_private.point(p_args))
   on conflict(owner_id) do update set name=excluded.name,area=excluded.area,address=excluded.address,
    capacity=excluded.capacity,demand=excluded.demand,category=excluded.category,vegetarian_only=excluded.vegetarian_only,
    geo=excluded.geo,verified=false returning * into org;
  if exists(select 1 from public.organization_verifications where organization_id=org.id and status='pending') then
   raise exception 'Your previous application is still pending.';
  end if;
  insert into public.organization_verifications(organization_id,document) values(org.id,object_path);
  perform fb_private.emit(id,'admin') from public.profiles where role='admin' and not suspended;
 when 'preferences' then
  update public.profiles set push_enabled=(p_args->>'push_enabled')::boolean where id=p.id;
 when 'register_device' then
  insert into public.device_tokens(user_id,token) values(p.id,p_args->>'token')
  on conflict(token) do update set user_id=excluded.user_id;
 when 'remove_device' then
  delete from public.device_tokens where user_id=p.id and token=p_args->>'token';
 when 'notification_read' then
  update public.notifications set read_at=now() where user_id=p.id and read_at is null
   and (p_args->>'id' is null or id=(p_args->>'id')::uuid);
 when 'feedback' then
  insert into public.reviews(user_id,body) values(p.id,trim(p_args->>'body'));
 when 'publish' then
  if p.role is distinct from 'donor' then raise exception 'Only donors can publish food.'; end if;
  did:=(p_args->>'id')::uuid;
  perform pg_advisory_xact_lock(hashtextextended(did::text,0));
  select * into d from public.food_donations where id=did;
  if found then
   if d.donor_id=p.id then return jsonb_build_object('id',did); end if;
   raise exception 'This donation ID is unavailable.';
  end if;
  if (p_args->>'prepared')::timestamptz>now() or (p_args->>'deadline')::timestamptz<=now() or
     (p_args->>'ready')::timestamptz>=(p_args->>'deadline')::timestamptz or
     (p_args->>'declared')::boolean is distinct from true then raise exception 'Review the handling declaration and pickup times.'; end if;
  if jsonb_array_length(coalesce(p_args->'images','[]'))>5 then raise exception 'Upload at most five images.'; end if;
  insert into public.food_donations(id,donor_id,stage,title,description,category,vegetarian,quantity,unit,servings,prepared,ready,deadline,
    storage,packaging,ingredients,allergens,handling,declared,area,address,contact,instructions,geo)
  values(did,p.id,'available',trim(p_args->>'title'),trim(p_args->>'description'),p_args->>'category',(p_args->>'vegetarian')::boolean,
    (p_args->>'quantity')::numeric,p_args->>'unit',(p_args->>'servings')::int,(p_args->>'prepared')::timestamptz,(p_args->>'ready')::timestamptz,
    (p_args->>'deadline')::timestamptz,trim(p_args->>'storage'),trim(p_args->>'packaging'),trim(p_args->>'ingredients'),trim(p_args->>'allergens'),
    coalesce(trim(p_args->>'handling'),''),true,trim(p_args->>'area'),trim(p_args->>'address'),trim(p_args->>'contact'),
    coalesce(trim(p_args->>'instructions'),''),fb_private.point(p_args));
  for item in select jsonb_array_elements_text(coalesce(p_args->'images','[]')) loop
   if not coalesce(fb_private.owned_object('donation-media',item,p.id),false) then raise exception 'A donation image could not be verified.'; end if;
   position:=position+1;
   insert into public.donation_images(donation_id,path,position) values(did,item,position);
  end loop;
  return jsonb_build_object('id',did);
 when 'message','read_chat','typing','report_chat' then
  cid:=(p_args->>'id')::uuid;
  if not exists(select 1 from public.conversation_members where conversation_id=cid and user_id=p.id) then raise exception 'Conversation unavailable.'; end if;
  select c.donation_id,case when c.member_a=p.id then c.member_b else c.member_a end into did,peer from public.conversations c where c.id=cid;
  if p_action='message' then
   object_path:=p_args->>'attachment';
   if object_path is not null and not fb_private.owned_object('chat-media',object_path,p.id) then raise exception 'Image unavailable.'; end if;
   insert into public.messages(id,conversation_id,sender_id,body,attachment)
   values((p_args->>'message_id')::uuid,cid,p.id,coalesce(trim(p_args->>'body'),''),object_path) on conflict(id) do nothing;
   if found then
    update public.conversation_members set typing_at=null where conversation_id=cid and user_id=p.id;
    update public.conversations set updated_at=now() where id=cid;
    perform fb_private.notice(peer,did,'New FoodBridge message','Open FoodBridge to view the message.');
   end if;
  elsif p_action='read_chat' then
   update public.conversation_members set last_read=now() where conversation_id=cid and user_id=p.id
   and exists(select 1 from public.messages m where m.conversation_id=cid and m.sender_id<>p.id and m.created_at>coalesce(last_read,'-infinity'));
   if not found then return '{"ok":true}'; end if;
  elsif p_action='typing' then
   update public.conversation_members set typing_at=now() where conversation_id=cid and user_id=p.id
    and coalesce(typing_at,'-infinity')<now()-interval '3 seconds';
   if not found then return '{"ok":true}'; end if;
  else
   insert into public.food_safety_reports(donation_id,reporter_id,conversation_id,reason)
    values(did,p.id,cid,trim(p_args->>'reason'));
  end if;
  perform fb_private.emit(peer,'chat');
 else
  did:=(p_args->>'id')::uuid;
  select * into d from public.food_donations where id=did for update;
  if d.id is null or not fb_private.can_view(d,p) then raise exception 'This donation is unavailable.'; end if;
  if p_action in ('request','accept','reject','assign','start','verify_pickup','issue_pickup') and d.deadline<=clock_timestamp() then
   raise exception 'The safe pickup deadline has passed.';
  end if;
  case p_action
   when 'save' then
    if (p_args->>'saved')::boolean then
     insert into public.saved_donations(user_id,donation_id) values(p.id,d.id) on conflict(user_id,donation_id) do nothing;
    else delete from public.saved_donations where user_id=p.id and donation_id=d.id; end if;
   when 'report' then
    if not exists(select 1 from public.food_safety_reports where reporter_id=p.id and donation_id=d.id and status='open') then
     insert into public.food_safety_reports(donation_id,reporter_id,reason) values(d.id,p.id,trim(p_args->>'reason'));
    end if;
   when 'request' then
    if d.stage='requested' and d.receiver_id=p.id then return '{"ok":true}'; end if;
    if p.role is distinct from 'ngo' or d.stage<>'available' or not exists(select 1 from public.organizations where owner_id=p.id and verified) then
     raise exception 'Only a verified receiver can request an available donation.'; end if;
    amount:=(p_args->>'quantity')::numeric;
    if amount is null or amount<=0 or amount>d.quantity then raise exception 'Enter a quantity within the available amount.'; end if;
    insert into public.donation_requests(donation_id,receiver_id,quantity) values(d.id,p.id,amount);
    update public.food_donations set stage='requested',receiver_id=p.id where id=d.id;
   when 'accept','reject' then
    if p.id is distinct from d.donor_id or d.stage<>'requested' then raise exception 'This request cannot be changed.'; end if;
    if p_action='accept' and not exists(select 1 from public.profiles r join public.organizations o on o.owner_id=r.id
       where r.id=d.receiver_id and not r.suspended and o.verified) then raise exception 'The receiver is unavailable.'; end if;
    update public.donation_requests set status=case when p_action='accept' then 'accepted' else 'rejected' end
     where donation_id=d.id and status='pending' returning * into req;
    if not found then raise exception 'The request is unavailable.'; end if;
    if p_action='accept' then
     update public.food_donations set stage='accepted',
      servings=case when servings is null then null else greatest(1,round(servings*req.quantity/quantity)::int) end,
      quantity=req.quantity where id=d.id;
     perform fb_private.pair(d.id,d.donor_id,d.receiver_id);
    else
     update public.food_donations set stage='available',receiver_id=null where id=d.id;
     perform fb_private.notice(d.receiver_id,d.id,'Request declined',d.title);
    end if;
   when 'assign' then
    if d.stage='assigned' and d.volunteer_id=p.id then return '{"ok":true}'; end if;
    if p.role is distinct from 'volunteer' or d.stage<>'accepted' then raise exception 'This delivery is unavailable.'; end if;
    insert into public.volunteer_assignments(donation_id,volunteer_id) values(d.id,p.id);
    update public.food_donations set stage='assigned',volunteer_id=p.id where id=d.id;
    perform fb_private.pair(d.id,d.donor_id,p.id);
    perform fb_private.pair(d.id,d.receiver_id,p.id);
   when 'start','transit','complete','cancel' then
    if p_action='start' and p.id=d.volunteer_id and d.stage='assigned' then next_stage:='pickup';
    elsif p_action='transit' and p.id=d.volunteer_id and d.stage='picked' then next_stage:='transit';
    elsif p_action='complete' and p.id=d.receiver_id and d.stage='delivered' then next_stage:='completed';
    elsif p_action='cancel' and p.id=d.donor_id and d.stage in ('available','requested','accepted','assigned','pickup') then next_stage:='cancelled';
    else raise exception 'This status change is unavailable.'; end if;
    update public.food_donations set stage=next_stage,completed_at=case when next_stage='completed' then now() end where id=d.id;
   when 'issue_pickup','issue_delivery','verify_pickup','verify_delivery' then
    purpose:=split_part(p_action,'_',2);
    if d.stage is distinct from (case when purpose='pickup' then 'pickup'::public.fb_stage else 'transit'::public.fb_stage end) then
     raise exception 'Verification is unavailable at this stage.';
    end if;
    select * into v from public.verification_codes where donation_id=d.id and kind=purpose for update;
    if p_action like 'issue_%' then
     if (purpose='pickup' and p.id is distinct from d.donor_id) or
        (purpose='delivery' and p.id is distinct from d.receiver_id) then raise exception 'You cannot issue this verification code.'; end if;
     if v.created_at>now()-interval '30 seconds' then raise exception 'Wait 30 seconds before issuing another code.'; end if;
     if purpose='pickup' then code:=encode(extensions.gen_random_bytes(16),'hex');
     else
      loop
       code:=encode(extensions.gen_random_bytes(3),'hex');
       amount:=('x'||code)::bit(24)::int;
       exit when amount<16000000;
      end loop;
      code:=lpad(mod(amount,1000000)::text,6,'0');
     end if;
     insert into public.verification_codes(donation_id,kind,digest,expires_at) values(d.id,purpose,
      extensions.crypt(code,extensions.gen_salt('bf',8)),
      least(now()+interval '10 minutes',case when purpose='pickup' then d.deadline else 'infinity'::timestamptz end))
     on conflict(donation_id,kind) do update set digest=excluded.digest,expires_at=excluded.expires_at,attempts=0,used_at=null,created_at=now();
     return jsonb_build_object('code',code);
    end if;
    if p.id is distinct from d.volunteer_id then raise exception 'Only the assigned volunteer can verify this handoff.'; end if;
    if purpose='pickup' and d.ready>clock_timestamp() then raise exception 'The pickup window has not opened yet.'; end if;
    if v.id is null or v.used_at is not null or v.expires_at<=clock_timestamp() or v.attempts>=5 then
     return '{"error":"Ask for a fresh verification code."}';
    end if;
    code:=trim(coalesce(p_args->>'code',''));
    if length(code) not in (6,32) or extensions.crypt(code,v.digest)<>v.digest then
     update public.verification_codes set attempts=attempts+1 where id=v.id;
     return '{"error":"The code did not match."}';
    end if;
    update public.verification_codes set used_at=now() where id=v.id;
    if purpose='pickup' then update public.food_donations set stage='picked' where id=d.id;
    else
     select sum(km) into amount from (select extensions.st_distance(geo,lag(geo) over(order by created_at,id))/1000 km
      from public.delivery_tracking where donation_id=d.id) segments where km between 0 and 5;
     update public.food_donations set stage='delivered',distance_travelled=amount where id=d.id;
     update public.volunteer_assignments set sharing=false where donation_id=d.id;
    end if;
   when 'sharing','position' then
    if p.id is distinct from d.volunteer_id or d.stage not in ('assigned','pickup','picked','transit') then
     raise exception 'Location sharing is available during your active delivery.'; end if;
    select * into job from public.volunteer_assignments where donation_id=d.id;
    if p_action='sharing' then
     update public.volunteer_assignments set sharing=(p_args->>'enabled')::boolean where id=job.id;
    else
     pt:=fb_private.point(p_args);
     if not job.sharing or pt is null then raise exception 'Enable sharing before submitting a location.'; end if;
     if exists(select 1 from public.delivery_tracking where donation_id=d.id and created_at>now()-interval '12 seconds') then
      return '{"ok":true}'; end if;
     insert into public.delivery_tracking(assignment_id,donation_id,geo) values(job.id,d.id,pt);
    end if;
    perform fb_private.emit(d.donor_id,'tracking'); perform fb_private.emit(d.receiver_id,'tracking');
  else raise exception 'Unknown action.';
  end case;
 end case;
 perform fb_private.emit(p.id,case when p_action='position' then 'tracking' else p_action end);
 return '{"ok":true}';
exception
 when check_violation or not_null_violation or invalid_text_representation or numeric_value_out_of_range
   or datetime_field_overflow or invalid_datetime_format then
  raise exception 'Check the required fields and their allowed values.';
 when unique_violation then raise exception 'This action conflicts with a previous submission.';
end $$;
revoke all on function public.fb_write(text,jsonb) from public,anon;
grant execute on function public.fb_write(text,jsonb) to authenticated;
