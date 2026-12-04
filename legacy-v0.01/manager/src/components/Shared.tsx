import {h,defineComponent} from 'vue';import Icon from './Icon';
export const Status=defineComponent({props:{label:{type:String,default:'只读预设'},tone:{type:String,default:'neutral'}},setup(p){return()=> <span class={['status',p.tone]}><i/>{p.label}</span>;}});
export const PageHeading=defineComponent({props:{title:{type:String,required:true},sub:{type:String,default:''}},setup(p,{slots}){return()=> <div class="page-heading"><div><h1>{p.title}</h1>{p.sub&&<p>{p.sub}</p>}</div>{slots.default?.()}</div>;}});
export const Notice=defineComponent({props:{text:{type:String,required:true}},setup(p){return()=> <div class="notice"><Icon name="info" size={18}/><span>{p.text}</span></div>;}});
