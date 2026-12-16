-- Run after schema.sql and meal-details.sql, before publishing the site.
begin;
alter table public.meals
  add column if not exists deferred boolean not null default false;
-- Existing SELECT and UPDATE policies from meal-details.sql restrict access
-- to members of the shared space. Grant only the additional column.
grant update (deferred) on public.meals to authenticated;
commit;
