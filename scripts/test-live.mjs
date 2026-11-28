// Opt-in integration checks. Run ONLY against a disposable development project.
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {createClient} from '@supabase/supabase-js';
const env=process.env;
if(env.ZAPYRA_ALLOW_TEST_WRITES!=='YES')throw Error('Set ZAPYRA_ALLOW_TEST_WRITES=YES only on a development database. This creates test records.');
const url=env.VITE_SUPABASE_URL,key=env.VITE_SUPABASE_PUBLISHABLE_KEY;
if(!url||!key||!/^https:\/\/[a-z0-9-]+\.supabase\.co\/?$/i.test(url))throw Error('Set development Supabase URL and public key');
let publicKey=key.startsWith('sb_publishable_');try{publicKey||=JSON.parse(Buffer.from(key.split('.')[1],'base64url')).role==='anon'}catch{}
if(!publicKey)throw Error('Only a publishable or anon key is allowed');
const client=()=>createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false,detectSessionInUrl:false}});
const a=client(),b=client(),anon=client();const marker='RC-TEST-'+randomUUID();let product,sku;
const ok=(r)=>{if(r.error)throw Error(r.error.message);return r.data};
const denied=(r)=>assert.ok(r.error||r.data==null||(Array.isArray(r.data)&&r.data.length===0),'Unexpected access granted');
try{
 const sa=ok(await a.auth.signInWithPassword({email:env.ZAPYRA_TEST_EMAIL_A,password:env.ZAPYRA_TEST_PASSWORD_A}));
 const sb=ok(await b.auth.signInWithPassword({email:env.ZAPYRA_TEST_EMAIL_B,password:env.ZAPYRA_TEST_PASSWORD_B}));assert.notEqual(sa.user.id,sb.user.id);
 for(const table of ['products','suppliers','listings','variants','pricing_history','prompts','prompt_versions','settings'])denied(await anon.from(table).select('*').limit(1));
 denied(await anon.from('products').insert({name:marker}).select());
 product=ok(await a.from('products').insert({name:marker,supplier_url:'https://www.aliexpress.us/item/1.html',cost:10}).select().single());
 denied(await b.from('products').select('*').eq('id',product.id));
 denied(await b.from('products').update({name:'Forbidden'}).eq('id',product.id).select());
 denied(await b.from('variants').insert({product_id:product.id,sku:marker+'-foreign'}).select());
 const changed=ok(await a.from('products').update({name:marker+' updated'}).eq('id',product.id).eq('revision',product.revision).select().single());
 denied(await a.from('products').update({name:'Stale edit'}).eq('id',product.id).eq('revision',product.revision).select());
 assert.ok((await a.from('products').update({status:'published'}).eq('id',product.id).select()).error);
 const listing=ok(await a.from('listings').select('*').eq('product_id',product.id).single());
 // Deliberately don't assign a real Etsy listing ID in the test.
 sku=ok(await a.from('variants').insert({product_id:product.id,sku:marker}).select().single());
 assert.ok((await a.from('variants').insert({product_id:product.id,sku:marker.toLowerCase()}).select()).error);
 assert.ok((await a.from('variants').update({sku:marker+'-changed'}).eq('id',sku.id).select()).error);
 assert.ok((await a.from('products').update({id:randomUUID()}).eq('id',product.id).select()).error);
 const snapshot=ok(await a.from('pricing_history').insert({product_id:product.id,inputs:{},list_price:30,sale_price:30,profit:10,margin:33.3333}).select().single());
 assert.ok((await a.from('pricing_history').update({profit:999}).eq('id',snapshot.id).select()).error);
 assert.ok(listing.product_id===product.id&&changed.revision>product.revision);
 console.log('Live authentication, anonymous/cross-owner access, revision, publication, unique SKU, immutable identity and pricing history checks passed.');
}finally{
 if(product){const r=await a.from('products').update({status:'archived'}).eq('id',product.id);if(r.error)console.warn('Archive test product manually:',product.id);else console.log('Test product archived:',product.id)}
 await Promise.allSettled([a.auth.signOut(),b.auth.signOut()]);
}
