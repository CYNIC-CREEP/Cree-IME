import {inject, type InjectionKey} from 'vue';
import type {Page,Theme} from '../data/types';
export interface UIState {page:Page;theme:Theme;collapsed:boolean;query:string;group:string;source:'phrases'|'builtins';global:string}
export const defaultState=():UIState=>{let theme:Theme='light';let collapsed=false;try{const x=localStorage.getItem('cree.theme');if(x==='dark'||x==='system'||x==='light')theme=x;collapsed=localStorage.getItem('cree.collapsed')==='1';}catch{}return {page:'home',theme,collapsed,query:'',group:'',source:'phrases',global:''};};
export const uiKey:InjectionKey<UIState>=Symbol('cree-ui');
export function useUI(){const s=inject(uiKey);if(!s)throw Error('UI store not provided');return s;}
export function navigate(s:UIState,page:Page,query=''){s.page=page;s.group='';s.query=query;s.global=query;s.source='phrases';}
