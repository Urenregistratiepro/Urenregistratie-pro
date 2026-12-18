-- V36.04: uitvoeren in Supabase SQL Editor. Nieuwe, afzonderlijke tabel.
begin;
create table public.uren_cloud_backups_v3604 (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 created_at timestamptz not null default now(),
 kind text not null check (kind in ('manual','daily')),
 day date not null,
 payload jsonb not null check (jsonb_typeof(payload)='object' and octet_length(payload::text)<=1048576),
 entry_count integer generated always as (jsonb_array_length(payload->'entries')) stored,
 constraint nonempty_entries check (jsonb_typeof(payload->'entries')='array' and entry_count is not null and entry_count > 0)
);
create index on public.uren_cloud_backups_v3604(user_id,created_at desc);
create unique index on public.uren_cloud_backups_v3604(user_id,day) where kind='daily';
alter table public.uren_cloud_backups_v3604 enable row level security;
revoke all on public.uren_cloud_backups_v3604 from public, anon, authenticated;
grant select on public.uren_cloud_backups_v3604 to authenticated;
grant insert(user_id,kind,day,payload) on public.uren_cloud_backups_v3604 to authenticated;
create policy own_read on public.uren_cloud_backups_v3604 for select to authenticated using ((select auth.uid())=user_id);
create policy own_insert on public.uren_cloud_backups_v3604 for insert to authenticated with check ((select auth.uid())=user_id);
-- Retentie: maximaal 20 herstelpunten per account, alleen na een geslaagde insert.
create function public.uren_backup_prune_v3604() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is distinct from new.user_id then raise exception 'Ongeldige eigenaar'; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(new.user_id::text,0));
 delete from public.uren_cloud_backups_v3604 b where b.user_id=new.user_id and b.id in
 (select x.id from public.uren_cloud_backups_v3604 x where x.user_id=new.user_id order by x.created_at desc,x.id desc offset 20);
 return new;
end; $$;
revoke all on function public.uren_backup_prune_v3604() from public, anon, authenticated;
create trigger prune_after_insert after insert on public.uren_cloud_backups_v3604 for each row execute function public.uren_backup_prune_v3604();
commit;
