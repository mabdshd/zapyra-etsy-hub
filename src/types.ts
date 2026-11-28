import type {Listing} from './core';
export type Product={id:string;owner:string;name:string;category:string;status:'draft'|'in_progress'|'ready'|'published'|'archived';supplier_id:string|null;supplier_url:string;supplier_title:string;supplier_description:string;cost:number|null;shipping:number|null;currency:string;notes:string;personalization_order:string;supplier_checked:string|null;prompt_ids:Record<string,string>;workflow:Record<string,boolean>;updated_at:string;revision:number};
export type Supplier={id:string;name:string;url:string;notes:string;revision:number};
export type ListingRow=Listing&{id:string;product_id:string;etsy_url:string;etsy_listing_id:string|null;actual_price:number|null;currency:string;revision:number};
export type Variant={id:string;product_id:string;sku:string;etsy_option:string;supplier_option:string;cost:number|null;price:number|null;retired:boolean;revision:number};
export type Prompt={id:string;title:string;category:string;content:string;archived:boolean;revision:number};
export type Pricing={id:string;product_id:string;inputs:Record<string,number>;list_price:number;sale_price:number;profit:number;margin:number;created_at:string};
export type Settings={id:string;assignments:Record<string,string>;revision:number};
export type Table='products'|'suppliers'|'listings'|'variants'|'prompts'|'pricing_history'|'settings'|'prompt_versions';
