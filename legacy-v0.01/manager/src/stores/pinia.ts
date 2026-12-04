import {defineStore} from 'pinia';
import {defaultState} from './ui';
export const useManagerStore=defineStore('manager',{state:defaultState});
