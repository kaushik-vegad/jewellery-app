-- My Jewellery: online database.
-- Supabase > SQL Editor > New query > paste all of this > Run.
-- It is safe to run again. It never deletes records.

create table if not exists public.members (
  user_id uuid primary key references auth.users (id) on delete cascade,
  name text not null,
  role text not null check (role in ('owner', 'helper'))
);

-- Every product, order, purchase and so on is one row here.
create table if not exists public.docs (
  kind text not null,
  id text not null,
  data jsonb not null,
  version integer not null default 1,
  updated_at timestamptz not null default clock_timestamp(),
  updated_by uuid,
  primary key (kind, id)
);
create index if not exists docs_updated_at on public.docs (updated_at);

-- Remembers finished saves, so a repeated request is not saved twice.
create table if not exists public.saves (
  id uuid primary key,
  saved_at timestamptz not null default now()
);

alter table public.members enable row level security;
alter table public.docs enable row level security;
alter table public.saves enable row level security;

create or replace function public.my_role() returns text
language sql stable security definer set search_path = '' as $$
  select role from public.members where user_id = auth.uid()
$$;

-- Records only an owner may see.
create or replace function public.owner_only(k text) returns boolean
language sql immutable set search_path = '' as $$
  select k not in ('shop', 'product', 'stock', 'photo', 'customer', 'order', 'counter')
$$;

drop policy if exists "see own membership" on public.members;
create policy "see own membership" on public.members
  for select to authenticated using (user_id = auth.uid());

drop policy if exists "read shop records" on public.docs;
create policy "read shop records" on public.docs
  for select to authenticated using (
    (select public.my_role()) = 'owner'
    or ((select public.my_role()) = 'helper' and not public.owner_only(kind))
  );

-- All changes in one save succeed together or not at all. If another phone
-- changed a record first, nothing is saved and the app loads the new data.
create or replace function public.save_docs(request uuid, changes jsonb)
returns text
language plpgsql security definer set search_path = '' as $$
declare
  who text := public.my_role();
  c jsonb;
  k text;
begin
  if who is null then
    raise exception 'not a member of this shop' using errcode = '42501';
  end if;
  insert into public.saves (id) values (request) on conflict do nothing;
  if not found then
    return 'repeat';
  end if;
  for c in select value from jsonb_array_elements(changes) order by value->>'kind', value->>'id'
  loop
    k := c->>'kind';
    if who <> 'owner' and k not in ('stock', 'customer', 'order', 'counter') then
      raise exception 'only an owner can change this' using errcode = '42501';
    end if;
    if (c->>'version')::int = 0 then
      insert into public.docs (kind, id, data, updated_by)
        values (k, c->>'id', c->'data', auth.uid())
        on conflict do nothing;
    else
      update public.docs
        set data = c->'data', version = version + 1,
            updated_at = clock_timestamp(), updated_by = auth.uid()
        where kind = k and id = c->>'id' and version = (c->>'version')::int;
    end if;
    if not found then
      raise exception 'conflict' using errcode = 'PT409';
    end if;
  end loop;
  return 'saved';
end
$$;

revoke all on public.members, public.docs, public.saves from anon, authenticated;
grant usage on schema public to authenticated;
grant select on public.members, public.docs to authenticated;
grant select on public.members, public.docs to service_role; -- for backups
revoke all on function public.save_docs(uuid, jsonb) from public, anon;
revoke all on function public.my_role() from public, anon;
grant execute on function public.save_docs(uuid, jsonb), public.my_role(),
  public.owner_only(text) to authenticated;
