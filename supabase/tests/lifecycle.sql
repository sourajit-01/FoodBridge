begin;
insert into auth.users(id,email) values
 ('10000000-0000-0000-0000-000000000001','donor@example.invalid'),
 ('10000000-0000-0000-0000-000000000002','ngo1@example.invalid'),
 ('10000000-0000-0000-0000-000000000003','vol@example.invalid'),
 ('10000000-0000-0000-0000-000000000004','ngo2@example.invalid'),
 ('10000000-0000-0000-0000-000000000005','admin@example.invalid');
update public.profiles set role='admin',name='Test administrator' where id='10000000-0000-0000-0000-000000000005';
set local role authenticated;
do $$
declare
 donor uuid:='10000000-0000-0000-0000-000000000001'; ngo uuid:='10000000-0000-0000-0000-000000000002';
 vol uuid:='10000000-0000-0000-0000-000000000003'; other uuid:='10000000-0000-0000-0000-000000000004';
 did uuid:='20000000-0000-0000-0000-000000000001'; expired_id uuid:='20000000-0000-0000-0000-000000000002';
 details jsonb; a jsonb:=jsonb_build_object('id',did); code text; cid text;
begin
 perform set_config('request.jwt.claim.sub',donor::text,true);
 begin
  perform public.fb_write('setup','{"role":"admin","name":"Test Donor","area":"Test City"}');
  raise sqlstate 'ZX001' using message='Role escalation succeeded';
 exception when raise_exception then null; end;
 perform public.fb_write('setup','{"role":"donor","name":"Test Donor","area":"Test City"}');
 if public.fb_read('chat')->'items' is distinct from '[]'::jsonb then
  raise exception 'New donor inbox is not empty';
 end if;
 perform set_config('request.jwt.claim.sub',ngo::text,true);
 perform public.fb_write('setup','{"role":"ngo","name":"Test Receiver","area":"Test City"}');
 perform set_config('request.jwt.claim.sub',other::text,true);
 perform public.fb_write('setup','{"role":"ngo","name":"Other Receiver","area":"Test City"}');
 perform set_config('request.jwt.claim.sub',vol::text,true);
 perform public.fb_write('setup','{"role":"volunteer","name":"Test Volunteer","area":"Test City"}');
end $$;
reset role;
insert into public.organizations(owner_id,name,area,address,capacity,demand,geo,verified) values
 ('10000000-0000-0000-0000-000000000002','Test Food Bank','Test City','1 Dropoff Way',60,25,
    extensions.st_setsrid(extensions.st_makepoint(77.6,12.96),4326)::extensions.geography,true),
 ('10000000-0000-0000-0000-000000000004','Other Food Bank','Test City','2 Dropoff Way',60,25,null,true);
set local role authenticated;
do $$
declare
 donor uuid:='10000000-0000-0000-0000-000000000001'; ngo uuid:='10000000-0000-0000-0000-000000000002';
 vol uuid:='10000000-0000-0000-0000-000000000003'; other uuid:='10000000-0000-0000-0000-000000000004';
 did uuid:='20000000-0000-0000-0000-000000000001'; expired_id uuid:='20000000-0000-0000-0000-000000000002';
 data jsonb; a jsonb:=jsonb_build_object('id',did); payload jsonb; code text; cid text; i int;
begin
 perform set_config('request.jwt.claim.sub',donor::text,true);
 payload:=a||'{"title":"Test food","description":"Test donation","category":"Prepared meals","vegetarian":true,"quantity":30,"unit":"kg","storage":"Chilled","packaging":"Sealed","ingredients":"Rice","allergens":"None declared","declared":true,"area":"Test City","address":"10 Private Lane","contact":"Test contact","lat":12.965,"lng":77.612}';
 payload:=payload||jsonb_build_object('prepared',now()-interval '2 hours','ready',now(),'deadline',now()+interval '2 hours');
 perform public.fb_write('publish',payload);
 perform public.fb_write('publish',payload);
 begin
  perform public.fb_write('publish',payload||jsonb_build_object('id',expired_id,'deadline',now()-interval '1 minute'));
  raise sqlstate 'ZX001' using message='Expired donation published';
 exception when raise_exception then null; end;
 perform set_config('request.jwt.claim.sub','10000000-0000-0000-0000-000000000005',true);
 if jsonb_array_length(public.fb_read('admin_donations')->'items')<>1 then raise exception 'Missing active donation for admin'; end if;
 perform set_config('request.jwt.claim.sub',ngo::text,true);
 data:=public.fb_read('discover','{"sort":"match","q":"Test"}');
 if jsonb_array_length(data->'items')<>1 or data->'items'->0->>'score' is null then raise exception 'Eligible match missing %',data; end if;
 data:=public.fb_read('detail',a);
 if data ? 'address' or data ? 'contact' then raise exception 'Leaked pickup details'; end if;
 perform public.fb_write('request',a||'{"quantity":24}');
 perform set_config('request.jwt.claim.sub',other::text,true);
 begin
  perform public.fb_write('request',a||'{"quantity":20}');
  raise sqlstate 'ZX001' using message='Duplicate claim succeeded';
 exception when raise_exception then null; end;
 begin
  perform public.fb_read('admin_users');
  raise sqlstate 'ZX001' using message='Admin data exposed';
 exception when raise_exception then null; end;
 begin
  execute 'select * from public.food_donations limit 1';
  raise sqlstate 'ZX001' using message='Direct private table access allowed';
 exception when insufficient_privilege then null; end;
 if exists(select 1 from public.app_events where user_id<>other) then raise exception 'Realtime data exposed'; end if;
 perform set_config('request.jwt.claim.sub',donor::text,true);
 perform public.fb_write('accept',a);
 data:=public.fb_read('detail',a);
 cid:=data->'conversations'->0->>'id';
 if data->>'quantity'<>'24.00' or cid is null then raise exception 'Missing accepted request or chat %',data; end if;
 perform public.fb_write('message',jsonb_build_object('id',cid,'message_id',gen_random_uuid(),'body','Test pickup'));
 data:=public.fb_read('chat')->'items';
 if jsonb_array_length(data) is distinct from 1 or data->0->>'id' is distinct from cid then
  raise exception 'Donor inbox did not include its conversation';
 end if;
 perform set_config('request.jwt.claim.sub',ngo::text,true);
 data:=public.fb_read('chat')->'items';
 if data->0->>'id' is distinct from cid or (data->0->>'unread')::int is distinct from 1 then
  raise exception 'Receiver inbox did not include its unread message';
 end if;
 perform set_config('request.jwt.claim.sub',other::text,true);
 if public.fb_read('chat')->'items' is distinct from '[]'::jsonb then
  raise exception 'An unrelated account could see the conversation';
 end if;
 begin
  perform public.fb_read('messages',jsonb_build_object('id',cid));
  raise sqlstate 'ZX001' using message='Unauthorized messages exposed';
 exception when raise_exception then null; end;
 perform set_config('request.jwt.claim.sub',vol::text,true);
 perform public.fb_write('assign',a);
 perform public.fb_write('start',a);
 perform public.fb_write('sharing',a||'{"enabled":true}');
 perform public.fb_write('position',a||'{"lat":12.97,"lng":77.6}');
 if public.fb_read('detail',a)->'tracking'->>'lat' is null then raise exception 'Live position missing'; end if;
 perform public.fb_write('sharing',a||'{"enabled":false}');
 if public.fb_read('detail',a)->'tracking'<>'null'::jsonb then raise exception 'Live position remained visible'; end if;
 perform set_config('request.jwt.claim.sub',donor::text,true);
 code:=public.fb_write('issue_pickup',a)->>'code';
 if length(code)<>32 then raise exception 'Pickup code length'; end if;
 perform set_config('request.jwt.claim.sub',vol::text,true);
 data:=public.fb_write('verify_pickup',a||'{"code":"000000"}');
 if not data ? 'error' then raise exception 'Bad code accepted'; end if;
 perform public.fb_write('verify_pickup',a||jsonb_build_object('code',code));
 begin
  perform public.fb_write('verify_pickup',a||jsonb_build_object('code',code));
  raise sqlstate 'ZX001' using message='Verification replay succeeded';
 exception when raise_exception then null; end;
 perform public.fb_write('transit',a);
 perform set_config('request.jwt.claim.sub',ngo::text,true);
 code:=public.fb_write('issue_delivery',a)->>'code';
 if code!~'^[0-9]{6}$' then raise exception 'Delivery code format'; end if;
 perform set_config('request.jwt.claim.sub',vol::text,true);
 perform public.fb_write('verify_delivery',a||jsonb_build_object('code',code));
 perform set_config('request.jwt.claim.sub',ngo::text,true);
 perform public.fb_write('complete',a);
 data:=public.fb_read('detail',a);
 if data->>'stage'<>'completed' or jsonb_array_length(data->'history')<>9 then raise exception 'Timeline incomplete %',data; end if;
 if (public.fb_read('impact')->>'completed')::int<>1 then raise exception 'Completed rescue missing from impact'; end if;
 if public.fb_read('achievements')->'items'->0->>'created_at' is null then raise exception 'First rescue badge missing'; end if;
end $$;
rollback;
