import {defineStore} from 'pinia'
export type Page='home'|'appearance'|'input'|'lexicon'|'rules'|'about'
export type LexiconTab='overview'|'personal'|'names'|'phrases'|'library'
export type Theme='system'|'light'|'dark'
export const useUI=defineStore('ui',{state:()=>({page:'home' as Page,lexiconTab:'overview' as LexiconTab,collapsed:localStorage.getItem('cree-sidebar')==='1',theme:(['system','light','dark'].includes(localStorage.getItem('cree-theme')||'')?localStorage.getItem('cree-theme'):'system') as Theme}),actions:{openLexicon(tab:LexiconTab='overview'){this.lexiconTab=tab;this.page='lexicon'},toggle(){this.collapsed=!this.collapsed;localStorage.setItem('cree-sidebar',this.collapsed?'1':'0')},setTheme(t:Theme){this.theme=t;localStorage.setItem('cree-theme',t)}}})
