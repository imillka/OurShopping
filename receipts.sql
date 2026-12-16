begin;
alter table public.shopping_items add constraint shopping_items_receipt_space_key unique (space_id,id);
create table public.receipts (
 id uuid primary key default gen_random_uuid(), space_id uuid not null references public.spaces(id) on delete cascade,
 store_name text not null check (char_length(btrim(store_name)) between 1 and 120),
 purchased_on date, note text, source_key text, created_at timestamptz not null default now(),
 unique(space_id,id), unique(space_id,source_key)
);
create table public.receipt_items (
 id uuid primary key default gen_random_uuid(), space_id uuid not null, receipt_id uuid not null,
 name text not null check (char_length(btrim(name)) between 1 and 300), quantity text,
 total_price numeric(12,2) not null check(total_price>=0), line_number integer not null check(line_number>0),
 unique(space_id,id), unique(receipt_id,line_number),
 foreign key(space_id,receipt_id) references public.receipts(space_id,id) on delete cascade
);
create table public.receipt_item_links (
 id uuid primary key default gen_random_uuid(), space_id uuid not null, receipt_item_id uuid not null, shopping_item_id uuid not null,
 allocated_price numeric(12,2) not null check(allocated_price>=0), allocated_quantity text, completes_purchase boolean not null default false,
 created_at timestamptz not null default now(), unique(receipt_item_id,shopping_item_id),
 foreign key(space_id,receipt_item_id) references public.receipt_items(space_id,id) on delete cascade,
 foreign key(space_id,shopping_item_id) references public.shopping_items(space_id,id) on delete cascade
);
create index receipt_links_shopping_idx on public.receipt_item_links(space_id,shopping_item_id);
alter table public.receipts enable row level security;
alter table public.receipt_items enable row level security;
alter table public.receipt_item_links enable row level security;
grant select on public.receipts,public.receipt_items,public.receipt_item_links to authenticated;
grant insert,delete on public.receipt_item_links to authenticated;
create policy "receipt members read" on public.receipts for select to authenticated using(public.is_space_member(space_id));
create policy "receipt item members read" on public.receipt_items for select to authenticated using(public.is_space_member(space_id));
create policy "receipt link members read" on public.receipt_item_links for select to authenticated using(public.is_space_member(space_id));
create policy "receipt link members add" on public.receipt_item_links for insert to authenticated with check(public.is_space_member(space_id));
create policy "receipt link members remove" on public.receipt_item_links for delete to authenticated using(public.is_space_member(space_id));
create function public.validate_receipt_allocation() returns trigger language plpgsql security invoker set search_path='' as $$
declare available numeric; used numeric;
begin
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(new.receipt_item_id::text,0));
 select total_price into available from public.receipt_items where id=new.receipt_item_id and space_id=new.space_id;
 if available is null then raise exception 'Товар чека не найден'; end if;
 if not exists(select 1 from public.shopping_items where id=new.shopping_item_id and space_id=new.space_id and not recipe_only) then
  raise exception 'Выберите продукт из списка покупок';
 end if;
 select coalesce(sum(allocated_price),0) into used from public.receipt_item_links where receipt_item_id=new.receipt_item_id;
 if used+new.allocated_price>available then raise exception 'Сумма привязок превышает стоимость товара'; end if;
 return new;
end $$;
create trigger validate_receipt_allocation before insert on public.receipt_item_links for each row execute function public.validate_receipt_allocation();
alter publication supabase_realtime add table public.receipts,public.receipt_items,public.receipt_item_links;
commit;