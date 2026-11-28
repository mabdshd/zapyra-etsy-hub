import {createClient} from '@supabase/supabase-js';
import type {Table,Settings} from './types';
import type {WorkflowRole} from './core';
const url=import.meta.env.VITE_SUPABASE_URL?.trim(),key=import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY?.trim();
function publicKey(k:string|undefined){if(!k)return false;if(k.startsWith('sb_publishable_'))return true;try{return JSON.parse(atob(k.split('.')[1].replace(/-/g,'+').replace(/_/g,'/'))).role==='anon'}catch{return false}}
export const configured=Boolean(url&&/^https:\/\/[a-z0-9-]+\.supabase\.co\/?$/i.test(url)&&publicKey(key));
export const db=configured?createClient(url!,key!):null;
function client(){if(!db)throw Error('Configure Supabase first.');return db}
export async function all<T>(table:Table){const result:T[]=[];for(let start=0;;start+=500){const {data,error}=await client().from(table).select('*').order('id').range(start,start+499);if(error)throw error;result.push(...(data as T[]));if(data.length<500)return result}}
export async function create<T>(table:Table,fields:object){const {data,error}=await client().from(table).insert(fields).select().single();if(error)throw error;return data as T}
export async function update<T>(table:Table,id:string,revision:number,fields:object){const {data,error}=await client().from(table).update(fields).eq('id',id).eq('revision',revision).select().maybeSingle();if(error)throw error;if(!data)throw Error('Record changed or was removed on another device. Refresh before editing again.');return data as T}
export async function remove(table:Table,id:string,revision:number){const {data,error}=await client().from(table).delete().eq('id',id).eq('revision',revision).select('id').maybeSingle();if(error)throw error;if(!data)throw Error('Record changed or was removed. Refresh before retrying.')}
export async function rpc<T>(name:string,args:object){const {data,error}=await client().rpc(name,args);if(error)throw error;return data as T}
export const message=(e:unknown)=>typeof e==='object'&&e&&'message'in e?String(e.message):String(e);

// Serialize same-tab preference changes. Read the latest revision before each write,
// preserving the other steps' selections. Existing RLS and revision guards still apply.
let workflowSaveQueue:Promise<unknown>=Promise.resolve();
export function rememberWorkflowPrompt(role:WorkflowRole,promptId:string):Promise<Settings>{
  const save=async()=>{
    const rows=await all<Settings>('settings');
    const current=rows[0];
    const assignments={...current?.assignments,[role]:promptId};
    return current?update<Settings>('settings',current.id,current.revision,{assignments}):create<Settings>('settings',{assignments});
  };
  const result=workflowSaveQueue.then(save,save);
  workflowSaveQueue=result.catch(()=>undefined);
  return result;
}
