-- Apply after 001 and 002, once per environment. No data deletion.
begin;
-- Disallow changing record identity, even through direct authenticated API requests.
create or replace function public.z4_revision() returns trigger language plpgsql set search_path='' as $$begin
 if new.id is distinct from old.id or new.owner is distinct from old.owner then
   raise exception 'Record identity and owner are immutable';
 end if;
 new.revision:=old.revision+1; new.updated_at:=now(); return new;
end;$$;
-- Owner and parent indexes for catalog, revision and export queries.
create index if not exists z4_products_owner_updated on public.products(owner,updated_at desc);
create index if not exists z4_products_owner_supplier on public.products(owner,supplier_id);
create index if not exists z4_variants_owner_product on public.variants(owner,product_id);
create index if not exists z4_pricing_owner_product on public.pricing_history(owner,product_id,created_at desc);
create index if not exists z4_prompts_owner_updated on public.prompts(owner,updated_at desc);
-- Explicitly revoke mutation rights on history even if default grants change.
revoke update,delete,truncate on public.pricing_history from anon,authenticated;
revoke insert,update,delete,truncate on public.prompt_versions from anon,authenticated;
revoke delete,truncate on public.products,public.listings,public.variants,public.prompts,public.settings from anon,authenticated;
revoke all on function public.z4_revision(),public.z4_new_listing(),public.z4_prompt_version(),public.z4_publish_guard(),public.z4_sku_guard(),public.z4_listing_guard() from public,anon,authenticated;
commit;
