create function fb_private.person() returns public.profiles language plpgsql stable security definer set search_path='' as $$
declare p public.profiles;
begin
 select * into p from public.profiles where id=auth.uid() and not suspended;
 if p.id is null then raise exception 'Your account is unavailable.'; end if;
 return p;
end $$;

create function fb_private.point(a jsonb) returns extensions.geography language sql immutable set search_path='' as $$
 select case when a->>'lat' is not null and a->>'lng' is not null and
  (a->>'lat')::double precision between -90 and 90 and (a->>'lng')::double precision between -180 and 180
 then extensions.st_setsrid(extensions.st_makepoint((a->>'lng')::double precision,(a->>'lat')::double precision),4326)::extensions.geography end
$$;

create function fb_private.can_view(d public.food_donations, p public.profiles) returns boolean language sql stable set search_path='' as $$
 select coalesce(p.id in (d.donor_id,d.receiver_id,d.volunteer_id) or p.role='admin'
 or p.role='ngo' and d.stage='available' and d.deadline>now() and exists(select 1 from public.profiles x where x.id=d.donor_id and not x.suspended)
 or p.role='volunteer' and d.stage='accepted' and d.deadline>now() and exists(select 1 from public.profiles x where x.id=d.donor_id and not x.suspended) and exists(select 1 from public.profiles x where x.id=d.receiver_id and not x.suspended),false)
$$;

create function fb_private.donation(d public.food_donations, p public.profiles, detailed boolean default false)
returns jsonb language plpgsql stable set search_path='' as $$
declare result jsonb; precise boolean; coords boolean;
begin
 precise := coalesce(p.id=d.donor_id or (p.id=d.volunteer_id or p.id=d.receiver_id)
  and d.stage in ('accepted','assigned','pickup','picked','transit','delivered'),false);
 coords := precise and d.geo is not null;
 result := (to_jsonb(d)-array['geo','address','contact','instructions','donor_id','receiver_id','volunteer_id']) ||
 jsonb_build_object(
  'donor_name',coalesce((select o.name from public.organizations o where o.owner_id=d.donor_id),'Food donor'),
  'verified',coalesce((select o.verified from public.organizations o where o.owner_id=d.donor_id),false),
  'images',coalesce((select jsonb_agg(i.path order by i.position) from public.donation_images i where i.donation_id=d.id),'[]'),
  'saved',exists(select 1 from public.saved_donations s where s.donation_id=d.id and s.user_id=p.id),
  'lat',case when coords then extensions.st_y(d.geo::extensions.geometry) when d.geo is not null then round(extensions.st_y(d.geo::extensions.geometry)::numeric,2) end,
  'lng',case when coords then extensions.st_x(d.geo::extensions.geometry) when d.geo is not null then round(extensions.st_x(d.geo::extensions.geometry)::numeric,2) end,
  'is_donor',coalesce(p.id=d.donor_id,false),'is_receiver',coalesce(p.id=d.receiver_id,false),
  'is_volunteer',coalesce(p.id=d.volunteer_id,false));
 if precise then
  result := result || jsonb_build_object('address',d.address,'contact',d.contact,'instructions',d.instructions);
 end if;
 if detailed and (coalesce(p.id in (d.donor_id,d.receiver_id,d.volunteer_id),false) or p.role='admin') then
  result := result || jsonb_build_object('history',(select coalesce(jsonb_agg(jsonb_build_object('stage',h.stage,'created_at',h.created_at) order by h.created_at),'[]') from public.donation_status_history h where h.donation_id=d.id),
   'request',(select jsonb_build_object('quantity',r.quantity,'organization',o.name) from public.donation_requests r left join public.organizations o on o.owner_id=r.receiver_id where r.donation_id=d.id and r.status in ('pending','accepted') limit 1),
   'conversations',(select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'name',other.name)),'[]') from public.conversations c join public.profiles other on other.id=case when c.member_a=p.id then c.member_b else c.member_a end where c.donation_id=d.id and p.id in(c.member_a,c.member_b)),
   'sharing',coalesce((select sharing from public.volunteer_assignments where donation_id=d.id),false),
   'dropoff',case when precise and d.receiver_id is not null then (select jsonb_build_object('address',o.address,'lat',extensions.st_y(o.geo::extensions.geometry),'lng',extensions.st_x(o.geo::extensions.geometry)) from public.organizations o where o.owner_id=d.receiver_id) end,
   'tracking',case when precise and d.stage in ('assigned','pickup','picked','transit','delivered') then (select jsonb_build_object('lat',extensions.st_y(t.geo::extensions.geometry),'lng',extensions.st_x(t.geo::extensions.geometry),'created_at',t.created_at) from public.delivery_tracking t join public.volunteer_assignments a on a.id=t.assignment_id where t.donation_id=d.id and a.sharing and t.created_at>now()-interval '15 minutes' order by t.created_at desc limit 1) end);
 end if;
 return result;
end $$;

create function public.fb_read(p_action text, p_args jsonb default '{}') returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare p public.profiles:=fb_private.person(); d public.food_donations; org public.organizations;
 start_point extensions.geography:=fb_private.point(p_args); data jsonb; cid uuid; period int;
begin
 case p_action
 when 'me' then
  select * into org from public.organizations where owner_id=p.id;
  return to_jsonb(p)||jsonb_build_object('organization',case when org.id is not null then
   (to_jsonb(org)-'geo')||jsonb_build_object('verification',(select status from public.organization_verifications where organization_id=org.id order by created_at desc limit 1)) end);
 when 'partners' then
  select jsonb_agg(to_jsonb(q)) into data from (select o.id,o.name,o.area,o.verified from public.organizations o
   join public.profiles x on x.id=o.owner_id where o.verified and x.role='ngo' and not x.suspended
   order by case when start_point is not null and o.geo is not null then extensions.st_distance(o.geo,start_point) end nulls last,o.name limit 20) q;
 when 'detail' then
  select * into d from public.food_donations where id=(p_args->>'id')::uuid;
  if d.id is null or not fb_private.can_view(d,p) then raise exception 'This donation is unavailable.'; end if;
  return fb_private.donation(d,p,true);
 when 'mine', 'discover', 'saved' then
  if p_action='discover' and p.role is distinct from 'ngo' and p.role is distinct from 'volunteer' then
   return jsonb_build_object('items','[]'::jsonb);
  end if;
  select * into org from public.organizations where owner_id=p.id and verified;
  start_point := coalesce(start_point,org.geo);
  with candidates as (
   select f as donation, f.id, f.deadline, f.created_at,
    case when start_point is not null and f.geo is not null then
     extensions.st_distance(start_point,extensions.st_snaptogrid(f.geo::extensions.geometry,0.01)::extensions.geography)/1000 end as km
   from public.food_donations f join public.profiles donor on donor.id=f.donor_id and not donor.suspended
   left join public.organizations store on store.owner_id=f.donor_id
   where ((p_action='mine' and p.id in(f.donor_id,f.receiver_id,f.volunteer_id))
    or (p_action='saved' and fb_private.can_view(f,p) and exists(select 1 from public.saved_donations s where s.user_id=p.id and s.donation_id=f.id))
    or (p_action='discover' and (p.role='ngo' and f.stage='available' or p.role='volunteer' and f.stage='accepted'
     and exists(select 1 from public.profiles r where r.id=f.receiver_id and not r.suspended)) and f.deadline>now()))
    and (nullif(p_args->>'q','') is null or f.title ilike '%'||left(p_args->>'q',100)||'%' or f.area ilike '%'||left(p_args->>'q',100)||'%')
    and (nullif(p_args->>'category','') is null or f.category=p_args->>'category')
    and (nullif(p_args->>'diet','') is null or f.vegetarian=(p_args->>'diet'='veg'))
    and (p_args->>'minimum' is null or f.quantity >= (p_args->>'minimum')::numeric)
    and (p_args->>'hours' is null or f.deadline <= now()+make_interval(hours=>(p_args->>'hours')::int))
    and (p_args->>'km' is null or start_point is not null and extensions.st_dwithin(f.geo,start_point,((p_args->>'km')::numeric+2)*1000))
    and (not coalesce((p_args->>'verified')::boolean,false) or store.verified)
   ),
   scores as (
    select c.*,
     case when org.id is not null and p.role='ngo' and c.km between 0 and 30 and c.deadline>now()+interval '20 min'
      and (c.donation).unit='kg' and (c.donation).quantity<=org.capacity and org.demand>0
      and (org.category='' or org.category=(c.donation).category)
      and (not org.vegetarian_only or (c.donation).vegetarian)
      then 0.30*(1-c.km/30) +
       0.25*(1-least(1,greatest(0,(extract(epoch from c.deadline-now())/60-20)/360))) +
       0.20*least((c.donation).quantity,org.demand)/greatest((c.donation).quantity,org.demand) +
       0.15*(c.donation).quantity/org.capacity +
       case when exists(select 1 from public.profiles v where v.role='volunteer' and not v.suspended
        and v.area=(c.donation).area and v.updated_at>now()-interval '30 days'
        and not exists(select 1 from public.food_donations j where j.volunteer_id=v.id and j.stage in ('assigned','pickup','picked','transit','delivered'))) then 0.10 else 0 end
     end score from candidates c
   ),
   page as (
    select * from scores where (p_args->>'km' is null or km<=(p_args->>'km')::numeric) and
     (coalesce(p_args->>'sort','')<>'match' or score is not null)
    order by case when p_args->>'sort'='match' then score end desc nulls last,
      case when p_args->>'sort'='distance' then km end nulls last,
      case when p_args->>'sort'='urgency' then deadline end nulls last, created_at desc,id
    offset least(2000,greatest(0,coalesce((p_args->>'offset')::int,0))) limit 20
   )
   select jsonb_agg(fb_private.donation(donation,p)||jsonb_build_object('distance_km',round(km::numeric,1),
    'score',round(score::numeric,2),'match_reason',case when score is not null then
    'Within range and pickup window. Fits your registered food category and capacity.' end)
    order by case when p_args->>'sort'='match' then score end desc nulls last,
      case when p_args->>'sort'='distance' then km end nulls last,
      case when p_args->>'sort'='urgency' then deadline end nulls last,created_at desc,id)
   into data from page;
 when 'notifications' then
  select jsonb_agg(to_jsonb(q)) into data from (select id,donation_id,title,body,read_at,created_at from public.notifications
   where user_id=p.id order by created_at desc limit 100) q;
 when 'chat' then
  select jsonb_agg(to_jsonb(q)) into data from (select c.id,other.name,d.title,c.updated_at,
   (select count(*) from public.messages m where m.conversation_id=c.id and m.sender_id<>p.id and m.created_at>coalesce(self.last_read,'-infinity')) unread
   from public.conversation_members self join public.conversations c on c.id=self.conversation_id
   join public.profiles other on other.id=case when c.member_a=p.id then c.member_b else c.member_a end
   join public.food_donations d on d.id=c.donation_id where self.user_id=p.id order by c.updated_at desc limit 100) q;
 when 'messages' then
  cid := (p_args->>'id')::uuid;
  if not exists(select 1 from public.conversation_members where conversation_id=cid and user_id=p.id) then raise exception 'Conversation unavailable.'; end if;
  select jsonb_agg(to_jsonb(q) order by q.created_at,q.id) into data from (select id,body,attachment,sender_id=p.id as mine,created_at
    from public.messages where conversation_id=cid order by created_at desc,id desc
    offset least(5000,greatest(0,coalesce((p_args->>'offset')::int,0))) limit 50) q;
  return jsonb_build_object('items',coalesce(data,'[]'),'peer',(select jsonb_build_object('last_read',cm.last_read,'typing',coalesce(cm.typing_at>now()-interval '6 seconds',false))
   from public.conversation_members cm where cm.conversation_id=cid and cm.user_id<>p.id));
 when 'impact' then
  period:=case when p_args->>'period'='week' then 7 else 30 end;
  select jsonb_build_object('completed',count(*) filter(where stage='completed'),
   'kg',coalesce(sum(quantity) filter(where stage='completed' and unit='kg'),0),
   'servings',coalesce(sum(case when unit='servings' then quantity else coalesce(servings,round(quantity/0.45)) end) filter(where stage='completed'),0),
   'km',coalesce(sum(distance_travelled) filter(where stage='completed'),0),'closed',count(*) filter(where stage in ('completed','cancelled','expired')),
   'volunteers',count(distinct volunteer_id) filter(where stage='completed'),
   'partners',(select count(*) from public.organizations o join public.profiles n on n.id=o.owner_id where n.role='ngo' and o.verified and not n.suspended))
   into data from public.food_donations where coalesce(completed_at,created_at)>now()-make_interval(days=>period)
   and ((p_args->>'scope'='community') or p.role='admin' or p.id in(donor_id,receiver_id,volunteer_id));
  return data || jsonb_build_object('trend',(select coalesce(jsonb_agg(to_jsonb(q) order by q.day),'[]') from (
   select (completed_at at time zone 'UTC')::date as day,count(*) total from public.food_donations
   where stage='completed' and completed_at>now()-make_interval(days=>period)
   and (p_args->>'scope'='community' or p.role='admin' or p.id in(donor_id,receiver_id,volunteer_id))
   group by 1) q));
 when 'achievements' then
  select jsonb_agg(to_jsonb(q)) into data from (select a.name,a.threshold,ua.created_at from public.achievements a
   left join public.user_achievements ua on ua.achievement_id=a.id and ua.user_id=p.id
   where a.role is null or a.role=p.role order by a.threshold) q;
 when 'admin_users','admin_orgs','admin_reports','admin_donations','admin_audit' then
  if p.role is distinct from 'admin' then raise exception 'Administrator access required.'; end if;
  case p_action
   when 'admin_users' then select jsonb_agg(to_jsonb(q)) into data from (select id,name,role,suspended,created_at from public.profiles order by created_at desc limit 100) q;
   when 'admin_orgs' then select jsonb_agg(to_jsonb(q)) into data from (select v.id,v.status,v.document,v.note,o.name,o.area from public.organization_verifications v
    join public.organizations o on o.id=v.organization_id order by v.created_at desc limit 100) q;
   when 'admin_reports' then select jsonb_agg(to_jsonb(q)) into data from (select * from public.food_safety_reports order by created_at desc limit 100) q;
   when 'admin_donations' then select jsonb_agg(fb_private.donation(q.donation,p)) into data from (select f as donation from public.food_donations f where stage not in ('completed','cancelled','expired') order by created_at desc limit 100) q;
   else select jsonb_agg(to_jsonb(q)) into data from (select * from public.audit_logs order by created_at desc limit 100) q;
  end case;
 else raise exception 'Unknown query.';
 end case;
 return jsonb_build_object('items',coalesce(data,'[]'));
end $$;
revoke all on function public.fb_read(text,jsonb) from public,anon;
grant execute on function public.fb_read(text,jsonb) to authenticated;
