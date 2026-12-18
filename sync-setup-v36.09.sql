begin;
create table if not exists public.uren_sync_v3609 (
 user_id uuid primary key references auth.users(id) on delete cascade,
 revision bigint not null check (revision > 0),
 payload jsonb not null check (jsonb_typeof(payload)='object' and coalesce(jsonb_typeof(payload->'entries')='array',false) and octet_length(payload::text)<=1048576),
 updated_at timestamptz not null default now()
);
alter table public.uren_sync_v3609 enable row level security;
revoke all on public.uren_sync_v3609 from public, anon, authenticated;
create or replace function public.uren_sync_read_v3609() returns jsonb language sql security definer set search_path = '' as $$
 select coalesce((select to_jsonb(t) - 'user_id' from public.uren_sync_v3609 t where t.user_id=auth.uid()),'null'::jsonb);
$$;
create or replace function public.uren_sync_write_v3609(expected bigint, data jsonb) returns bigint language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); result bigint;
begin
 if uid is null then raise exception 'Authentication required'; end if;
 if expected=0 then
 insert into public.uren_sync_v3609(user_id,revision,payload) values(uid,1,data) on conflict do nothing returning revision into result;
 else
 update public.uren_sync_v3609 set revision=revision+1,payload=data,updated_at=now() where user_id=uid and revision=expected returning revision into result;
 end if;
 if result is null then raise exception 'Sync conflict' using errcode='40001'; end if;
 return result;
end; $$;
revoke all on function public.uren_sync_read_v3609() from public,anon,authenticated;
revoke all on function public.uren_sync_write_v3609(bigint,jsonb) from public,anon,authenticated;
grant execute on function public.uren_sync_read_v3609() to authenticated;
grant execute on function public.uren_sync_write_v3609(bigint,jsonb) to authenticated;
commit;
