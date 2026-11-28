-- Run in a NEW project. Transactional, intentionally one-time migration.
begin;
create table public.suppliers (
 id uuid primary key default gen_random_uuid(), owner uuid not null default auth.uid() references auth.users(id) on delete cascade,
 name text not null check(length(btrim(name))>0), url text not null default '', notes text not null default '',
 revision integer not null default 1, updated_at timestamptz not null default now(), unique(owner,id)
);
create table public.products (
 id uuid primary key default gen_random_uuid(), owner uuid not null default auth.uid() references auth.users(id) on delete cascade,
 name text not null check(length(btrim(name))>0), category text not null default '', status text not null default 'draft' check(status in ('draft','in_progress','ready','published','archived')),
 supplier_id uuid, supplier_url text not null default '', supplier_title text not null default '', supplier_description text not null default '',
 cost numeric(14,2) check(cost>=0), shipping numeric(14,2) check(shipping>=0), currency text not null default 'USD' check(currency ~ '^[A-Z]{3}$'),
 notes text not null default '', personalization_order text not null default '', supplier_checked date,
 prompt_ids jsonb not null default '{}' check(jsonb_typeof(prompt_ids)='object'), workflow jsonb not null default '{}' check(jsonb_typeof(workflow)='object'),
 revision integer not null default 1, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), unique(owner,id),
 foreign key(owner,supplier_id) references public.suppliers(owner,id) on delete restrict
);
create table public.listings (
 id uuid primary key default gen_random_uuid(), owner uuid not null default auth.uid() references auth.users(id) on delete cascade, product_id uuid not null,
 etsy_url text not null default '', etsy_listing_id text generated always as (substring(etsy_url from '/listing/([0-9]+)')) stored,
 title text not null default '', description text not null default '', tags text not null default '', category text not null default '', attributes text not null default '', personalization text not null default '', verification text not null default '',
 actual_price numeric(14,2) check(actual_price>0), currency text not null default 'USD' check(currency ~ '^[A-Z]{3}$'), revision integer not null default 1, updated_at timestamptz not null default now(),
 unique(owner,product_id), unique(owner,etsy_listing_id), foreign key(owner,product_id) references public.products(owner,id) on delete cascade
);
-- Single SKU namespace. A simple product has one variant row with no options.
create table public.variants (
 id uuid primary key default gen_random_uuid(), owner uuid not null default auth.uid() references auth.users(id) on delete cascade, product_id uuid not null,
 sku text not null check(length(btrim(sku)) between 1 and 100), sku_key text generated always as (upper(btrim(sku))) stored,
 etsy_option text not null default '', supplier_option text not null default '', cost numeric(14,2) check(cost>=0), price numeric(14,2) check(price>0), retired boolean not null default false,
 revision integer not null default 1, updated_at timestamptz not null default now(), unique(owner,sku_key), foreign key(owner,product_id) references public.products(owner,id) on delete cascade,
 check(length(btrim(etsy_option))=0 or length(btrim(supplier_option))>0)
);
create table public.pricing_history (
 id uuid primary key default gen_random_uuid(), owner uuid not null default auth.uid() references auth.users(id) on delete cascade, product_id uuid not null,
 inputs jsonb not null check(jsonb_typeof(inputs)='object'), list_price numeric(14,2) not null check(list_price>0), sale_price numeric(14,2) not null check(sale_price>0), profit numeric(14,2) not null, margin numeric(12,4) not null,
 created_at timestamptz not null default now(), foreign key(owner,product_id) references public.products(owner,id) on delete cascade
);
create table public.prompts (
 id uuid primary key default gen_random_uuid(), owner uuid not null default auth.uid() references auth.users(id) on delete cascade,
 title text not null check(length(btrim(title))>0), category text not null default '', content text not null check(length(btrim(content))>0), archived boolean not null default false,
 revision integer not null default 1, updated_at timestamptz not null default now(), unique(owner,id)
);
create table public.prompt_versions (
 id uuid primary key default gen_random_uuid(), owner uuid not null default auth.uid() references auth.users(id) on delete cascade, prompt_id uuid not null, version integer not null,
 title text not null, category text not null, content text not null, created_at timestamptz not null default now(), unique(owner,prompt_id,version), foreign key(owner,prompt_id) references public.prompts(owner,id) on delete cascade
);
create table public.settings (
 id uuid primary key default auth.uid(), owner uuid not null default auth.uid() references auth.users(id) on delete cascade, check(id=owner),
 assignments jsonb not null default '{}' check(jsonb_typeof(assignments)='object'), revision integer not null default 1, updated_at timestamptz not null default now()
);
create function public.z4_revision() returns trigger language plpgsql set search_path='' as $$begin new.revision:=old.revision+1;new.updated_at:=now();return new;end;$$;
do $$declare t text;begin foreach t in array array['suppliers','products','listings','variants','prompts','settings'] loop
 execute format('create trigger bump_revision before update on public.%I for each row execute function public.z4_revision()',t);
end loop;end;$$;
create function public.z4_new_listing() returns trigger language plpgsql set search_path='' as $$begin insert into public.listings(owner,product_id) values(new.owner,new.id);return new;end;$$;
create trigger new_listing after insert on public.products for each row execute function public.z4_new_listing();
create function public.z4_prompt_version() returns trigger language plpgsql security definer set search_path='' as $$begin
 if tg_op='INSERT' or new.content is distinct from old.content or new.title is distinct from old.title or new.category is distinct from old.category then
 insert into public.prompt_versions(owner,prompt_id,version,title,category,content) values(new.owner,new.id,new.revision,new.title,new.category,new.content);end if;return new;end;$$;
create trigger prompt_version after insert or update on public.prompts for each row execute function public.z4_prompt_version();
-- Every owner field is constrained by RLS; cross-owner foreign keys are impossible.
do $$declare t text;begin foreach t in array array['suppliers','products','listings','variants','pricing_history','prompts','prompt_versions','settings'] loop
 execute format('alter table public.%I enable row level security',t);
 execute format('revoke all on public.%I from anon, authenticated',t);
 execute format('grant select on public.%I to authenticated',t);
 execute format('create policy owner_access on public.%I for all to authenticated using (owner=auth.uid()) with check (owner=auth.uid())',t);
end loop;end;$$;
grant insert,update on public.products,public.listings,public.variants,public.prompts,public.settings,public.suppliers to authenticated;
grant delete on public.suppliers to authenticated;
grant insert on public.pricing_history to authenticated;
-- Published records are archived; SKU and price history are retained. No direct hard deletes.
create function public.z4_publish_guard() returns trigger language plpgsql set search_path='' as $$begin
 if new.status='published' then
 if new.cost is null or new.supplier_url !~ '^https://([A-Za-z0-9-]+\.)*aliexpress\.com(/|$)' or not exists(select 1 from public.listings l where l.owner=new.owner and l.product_id=new.id and l.etsy_url ~ '^https://([A-Za-z0-9-]+\.)*etsy\.com/([^/]+/)*listing/[0-9]+(/|$|[?])' and l.etsy_listing_id is not null and l.actual_price>0 and length(btrim(l.title))>0) or not exists(select 1 from public.variants v where v.owner=new.owner and v.product_id=new.id and not v.retired) then raise exception 'Publication requires supplier URL and cost, Etsy title, URL and price, and an active SKU';end if;end if;return new;end;$$;
create trigger publication_guard before insert or update on public.products for each row execute function public.z4_publish_guard();
-- Keep historical SKU values immutable, and serialize publication-related edits per product.
create function public.z4_sku_guard() returns trigger language plpgsql set search_path='' as $$begin
 if new.sku is distinct from old.sku or new.product_id is distinct from old.product_id then raise exception 'SKU identity is permanent. Retire the existing SKU and add a new one.';end if;
 if new.retired and not old.retired then
 perform 1 from public.products where owner=new.owner and id=new.product_id for update;
 if exists(select 1 from public.products p where p.owner=new.owner and p.id=new.product_id and p.status='published') and not exists(select 1 from public.variants v where v.owner=new.owner and v.product_id=new.product_id and v.id<>new.id and not v.retired) then raise exception 'Keep an active SKU or archive the product first';end if;
 end if;return new;end;$$;
create trigger sku_guard before update on public.variants for each row execute function public.z4_sku_guard();
create function public.z4_listing_guard() returns trigger language plpgsql set search_path='' as $$begin
 if new.product_id is distinct from old.product_id then raise exception 'Listing identity is permanent';end if;
 perform 1 from public.products where owner=new.owner and id=new.product_id for update;
 if exists(select 1 from public.products p where p.owner=new.owner and p.id=new.product_id and p.status='published') and (new.actual_price is null or new.actual_price<=0 or new.etsy_url !~ '^https://([A-Za-z0-9-]+\.)*etsy\.com/([^/]+/)*listing/[0-9]+(/|$|[?])' or length(btrim(new.title))=0) then raise exception 'Published listing needs a title, URL and actual price';end if;
 return new;end;$$;
create trigger listing_guard before update on public.listings for each row execute function public.z4_listing_guard();
-- Atomic import. Existing unique SKUs/listing IDs cause the entire batch to roll back.
create function public.z4_import(rows jsonb) returns integer language plpgsql security invoker set search_path='' as $$declare r jsonb;p uuid;n integer:=0;begin
 if auth.uid() is null or jsonb_typeof(rows)<>'array' or jsonb_array_length(rows)>500 then raise exception 'Invalid import';end if;
 for r in select value from jsonb_array_elements(rows) loop
 insert into public.products(name,supplier_url,cost) values(r->>'title',r->>'supplier_url',(r->>'cost')::numeric) returning id into p;
 update public.listings set title=r->>'title',etsy_url=r->>'etsy_url',actual_price=(r->>'actual_price')::numeric where product_id=p and owner=auth.uid();
 insert into public.variants(product_id,sku) values(p,r->>'sku');
 update public.products set status='published' where id=p and owner=auth.uid();n:=n+1;
 end loop;return n;end;$$;
revoke all on function public.z4_import(jsonb) from public,anon;
grant execute on function public.z4_import(jsonb) to authenticated;
revoke all on function public.z4_revision(),public.z4_new_listing(),public.z4_prompt_version(),public.z4_publish_guard(),public.z4_sku_guard(),public.z4_listing_guard() from public,anon;
commit;
