export interface Phrase {group:string; code:string; value:string; weight:number; rime_text:string; status:string}
export interface Builtin {group:string; code:string; title:string; example:string}
export interface Rule {process:string; ascii:boolean}
export type Theme = 'light'|'dark'|'system';
export type Page = 'home'|'search'|'appearance'|'input'|'keys'|'dictionary'|'phrases'|'math'|'rules'|'stats'|'backup'|'updates'|'advanced';
