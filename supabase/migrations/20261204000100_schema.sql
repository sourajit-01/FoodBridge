create schema if not exists extensions;
create extension if not exists postgis with schema extensions;
create extension if not exists pgcrypto with schema extensions;
create schema if not exists fb_private;
revoke all on schema fb_private from public, anon, authenticated;

create type public.fb_role as enum ('donor','ngo','volunteer','admin');
create type public.fb_stage as enum ('draft','available','requested','accepted','assigned','pickup','picked','transit','delivered','completed','cancelled','expired');

create table public.profiles (
 id uuid primary key references auth.users on delete cascade,
 name text not null default '', area text not null default '', role public.fb_role,
 suspended boolean not null default false, push_enabled boolean not null default true,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create function fb_private.new_user() returns trigger language plpgsql security definer set search_path='' as $$
begin insert into public.profiles(id) values(new.id) on conflict do nothing; return new; end $$;
create trigger fb_new_user after insert on auth.users for each row execute function fb_private.new_user();

create table public.organizations (
 id uuid primary key default gen_random_uuid(), owner_id uuid not null unique references public.profiles on delete cascade,
 name text not null check(length(name) between 2 and 100), area text not null, address text not null,
 capacity numeric(10,2) not null default 0 check(capacity>=0), demand numeric(10,2) not null default 0 check(demand>=0),
 category text not null default '', vegetarian_only boolean not null default false,
 geo extensions.geography(Point,4326), verified boolean not null default false,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table public.organization_verifications (
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations on delete cascade,
 document text not null, status text not null default 'pending' check(status in ('pending','approved','rejected')),
 note text not null default '', reviewed_by uuid references public.profiles on delete set null,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create unique index one_pending_verification on public.organization_verifications(organization_id) where status='pending';
create table public.food_donations (
 id uuid primary key default gen_random_uuid(), donor_id uuid references public.profiles on delete set null,
 receiver_id uuid references public.profiles on delete set null, volunteer_id uuid references public.profiles on delete set null,
 stage public.fb_stage not null default 'draft',
 title text not null check(length(title) between 3 and 100), description text not null check(length(description) between 3 and 1600),
 category text not null check(category in ('Prepared meals','Bakery','Fresh produce','Packaged food','Other')),
 vegetarian boolean not null, quantity numeric(10,2) not null check(quantity>0 and quantity<=10000),
 unit text not null check(unit in ('kg','servings')), servings integer check(servings between 1 and 100000),
 prepared timestamptz not null, ready timestamptz not null, deadline timestamptz not null,
 storage text not null check(length(storage) between 2 and 240),
 packaging text not null check(length(packaging) between 2 and 240),
 ingredients text not null check(length(ingredients) between 2 and 500),
 allergens text not null check(length(allergens) between 2 and 500),
 handling text not null default '' check(length(handling)<=500),
 declared boolean not null check(declared),
 area text not null check(length(area) between 2 and 100), address text not null check(length(address) between 3 and 300),
 contact text not null check(length(contact) between 5 and 100), instructions text not null default '' check(length(instructions)<=500),
 geo extensions.geography(Point,4326),
 distance_travelled numeric(10,3), completed_at timestamptz,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 check(prepared<=ready and ready<deadline)
);
create index donation_discovery on public.food_donations(deadline,created_at,id) where stage='available';
create index donation_geo on public.food_donations using gist(geo) where stage='available';
create index donation_donor on public.food_donations(donor_id,created_at desc);
create index donation_receiver on public.food_donations(receiver_id,created_at desc);
create index donation_volunteer on public.food_donations(volunteer_id,created_at desc);
create index organization_geo on public.organizations using gist(geo) where verified;
create table public.donation_images (
 id uuid primary key default gen_random_uuid(), donation_id uuid not null references public.food_donations on delete cascade,
 path text not null unique, position integer not null check(position between 1 and 5),
 created_at timestamptz not null default now(), unique(donation_id,position)
);
create table public.donation_requests (
 id uuid primary key default gen_random_uuid(), donation_id uuid not null references public.food_donations on delete cascade,
 receiver_id uuid not null references public.profiles on delete cascade, quantity numeric(10,2) not null check(quantity>0),
 status text not null default 'pending' check(status in ('pending','accepted','rejected','cancelled','expired')),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create unique index one_open_request on public.donation_requests(donation_id) where status in ('pending','accepted');
create table public.volunteer_assignments (
 id uuid primary key default gen_random_uuid(), donation_id uuid not null unique references public.food_donations on delete cascade,
 volunteer_id uuid not null references public.profiles on delete cascade, sharing boolean not null default false,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table public.delivery_tracking (
 id uuid primary key default gen_random_uuid(), assignment_id uuid not null references public.volunteer_assignments on delete cascade,
 donation_id uuid not null references public.food_donations on delete cascade,
 geo extensions.geography(Point,4326) not null, created_at timestamptz not null default now()
);
create index delivery_latest on public.delivery_tracking(donation_id,created_at desc);
create table public.donation_status_history (
 id uuid primary key default gen_random_uuid(), donation_id uuid not null references public.food_donations on delete cascade,
 stage public.fb_stage not null, actor_id uuid references public.profiles on delete set null,
 created_at timestamptz not null default now()
);
create index history_donation on public.donation_status_history(donation_id,created_at);
create table public.conversations (
 id uuid primary key default gen_random_uuid(), donation_id uuid not null references public.food_donations on delete cascade,
 member_a uuid not null references public.profiles on delete cascade, member_b uuid not null references public.profiles on delete cascade,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 check(member_a<member_b), unique(donation_id,member_a,member_b)
);
create table public.conversation_members (
 id uuid primary key default gen_random_uuid(), conversation_id uuid not null references public.conversations on delete cascade,
 user_id uuid not null references public.profiles on delete cascade, last_read timestamptz,
 typing_at timestamptz, created_at timestamptz not null default now(), unique(conversation_id,user_id)
);
create index member_user on public.conversation_members(user_id,conversation_id);
create table public.messages (
 id uuid primary key default gen_random_uuid(), conversation_id uuid not null references public.conversations on delete cascade,
 sender_id uuid references public.profiles on delete set null, body text not null default '' check(length(body)<=2000),
 attachment text unique, created_at timestamptz not null default now(), check(length(body)>0 or attachment is not null)
);
create index messages_thread on public.messages(conversation_id,created_at desc,id);
create table public.notifications (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references public.profiles on delete cascade,
 donation_id uuid references public.food_donations on delete cascade, title text not null,
 body text not null, read_at timestamptz, dedupe_key text unique, push_at timestamptz,
 created_at timestamptz not null default now()
);
create index notifications_owner on public.notifications(user_id,created_at desc);
create index notifications_pending on public.notifications(created_at) where push_at is null;
create table public.verification_codes (
 id uuid primary key default gen_random_uuid(), donation_id uuid not null references public.food_donations on delete cascade,
 kind text not null check(kind in ('pickup','delivery')), digest text not null, attempts integer not null default 0,
 expires_at timestamptz not null, used_at timestamptz, created_at timestamptz not null default now(),
 unique(donation_id,kind)
);
create table public.food_safety_reports (
 id uuid primary key default gen_random_uuid(), donation_id uuid references public.food_donations on delete set null,
 reporter_id uuid references public.profiles on delete set null, conversation_id uuid references public.conversations on delete set null,
 reason text not null check(length(reason) between 5 and 1000),
 status text not null default 'open' check(status in ('open','resolved')),
 resolution text, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table public.reviews (
 id uuid primary key default gen_random_uuid(), user_id uuid references public.profiles on delete set null,
 body text not null check(length(body) between 5 and 1000), created_at timestamptz not null default now()
);
create table public.achievements (
 id uuid primary key default gen_random_uuid(), name text not null unique, threshold integer not null check(threshold>0),
 role public.fb_role, created_at timestamptz not null default now()
);
insert into public.achievements(name,threshold,role) values
 ('First Rescue',1,null),('Food Hero',5,null),('Community Champion',15,null),
 ('Zero Waste Warrior',30,'donor'),('Helping Hands',5,'volunteer'),('Sustainability Ambassador',50,null);
create table public.user_achievements (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references public.profiles on delete cascade,
 achievement_id uuid not null references public.achievements on delete cascade,
 created_at timestamptz not null default now(), unique(user_id,achievement_id)
);
create table public.device_tokens (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references public.profiles on delete cascade,
 token text not null unique check(length(token) between 20 and 4096), created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index devices_user on public.device_tokens(user_id);
create table public.audit_logs (
 id uuid primary key default gen_random_uuid(), actor_id uuid references public.profiles on delete set null,
 action text not null, target_id uuid, detail jsonb not null default '{}', created_at timestamptz not null default now()
);
create table public.saved_donations (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references public.profiles on delete cascade,
 donation_id uuid not null references public.food_donations on delete cascade,
 created_at timestamptz not null default now(), unique(user_id,donation_id)
);
create table public.app_events (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references public.profiles on delete cascade,
 kind text not null, created_at timestamptz not null default now()
);
create index events_owner on public.app_events(user_id,created_at desc);
create table fb_private.rate_limits (
 user_id uuid not null references public.profiles on delete cascade, action text not null, bucket bigint not null,
 hits integer not null, primary key(user_id,action,bucket)
);
create function fb_private.stamp() returns trigger language plpgsql set search_path='' as $$
begin new.updated_at=now(); return new; end $$;
do $$ declare tbl text; begin
 foreach tbl in array array['profiles','organizations','organization_verifications','food_donations','donation_requests',
  'volunteer_assignments','conversations','food_safety_reports','device_tokens'] loop
  execute format('create trigger stamp before update on public.%I for each row execute function fb_private.stamp()',tbl);
 end loop;
 foreach tbl in array array['profiles','organizations','organization_verifications','food_donations','donation_images',
  'donation_requests','volunteer_assignments','delivery_tracking','donation_status_history','conversations',
  'conversation_members','messages','notifications','verification_codes','food_safety_reports','reviews',
  'achievements','user_achievements','device_tokens','audit_logs','saved_donations','app_events'] loop
  execute format('alter table public.%I enable row level security',tbl);
  execute format('revoke all on public.%I from public, anon, authenticated',tbl);
 end loop;
end $$;
grant select on public.app_events to authenticated;
create policy own_events on public.app_events for select to authenticated using (auth.uid()=user_id);
do $$ begin
 if exists(select 1 from pg_publication where pubname='supabase_realtime') then
  alter publication supabase_realtime add table public.app_events;
 end if;
end $$;
