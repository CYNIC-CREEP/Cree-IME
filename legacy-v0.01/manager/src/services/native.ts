import {isTauri} from '@tauri-apps/api/core';
import {getCurrentWindow} from '@tauri-apps/api/window';
import {writeText} from '@tauri-apps/plugin-clipboard-manager';
import {browserRuntime,type Runtime} from './runtime';
export const runtime:Runtime=isTauri()?{native:true,copy:writeText,async windowAction(action){const w=getCurrentWindow();if(action==='minimize')await w.minimize();else if(action==='maximize')await w.toggleMaximize();else await w.close();}}:browserRuntime;
