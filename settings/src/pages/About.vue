<script setup lang="ts">import {FolderOpen,RotateCw} from 'lucide-vue-next';import {act,busy,isNative} from '../services/native';import {displayVersion} from '../services/version'
import {ref,onMounted} from 'vue'
import {invoke} from '@tauri-apps/api/core'
import CreeSwitch from '../components/CreeSwitch.vue'
import HelpTip from '../components/HelpTip.vue'
type SystemInput={default_override:string,is_default:boolean,autostart:boolean}
const system=ref<SystemInput|null>(null)
const systemBusy=ref(false),systemError=ref('')
async function updateSystem(command:string,args?:Record<string,unknown>){
  if(!isNative||systemBusy.value)return
  systemBusy.value=true;systemError.value=''
  try{system.value=await invoke<SystemInput>(command,args)}catch(e){systemError.value=String(e)}
  finally{systemBusy.value=false}
}
onMounted(()=>void updateSystem('system_input_status'))
</script><template><section class="page"><h1>关于</h1><div class="hero"><span class="brand-icon hero-icon">Cree</span><div><h2>Cree IME</h2><small>{{displayVersion}} Beta</small></div></div><div class="panel"><div class="setting"><span>输入引擎</span><small>librime 1.13.1</small></div><div class="setting"><span>方案</span><small>万象 Base 18.2.1</small></div><div class="setting"><span>用户目录</span><button class="icon-button" aria-label="打开用户目录" :disabled="!isNative||busy" @click="act('open_user_dir')"><FolderOpen :size="18"/></button></div></div><div class="panel maintenance"><div class="setting"><span>程序目录</span><button class="icon-button" title="程序目录" :disabled="!isNative||busy" @click="act('maintenance',{action:'program'})"><FolderOpen :size="17"/></button></div><div class="setting"><span>日志目录</span><button class="icon-button" title="日志目录" :disabled="!isNative||busy" @click="act('maintenance',{action:'logs'})"><FolderOpen :size="17"/></button></div><div class="setting"><span class="field-label">重启输入法服务<HelpTip text="输入异常时可重新启动后台服务。请先确认或取消尚未上屏的内容。"/></span><button class="icon-button" title="重启服务" :disabled="!isNative||busy" @click="act('maintenance',{action:'restart'},'已请求重启')"><RotateCw :size="17"/></button></div></div><h2 class="section-label">系统集成</h2><div class="panel"><div class="setting"><span class="field-label">设为默认输入法<HelpTip text="登录 Windows 后优先选择 Cree IME，不限制手动切换其他输入法。"/></span><CreeSwitch label="默认输入法" :model-value="system?.is_default??false" :disabled="!system||systemBusy" @update:model-value="updateSystem('set_system_default',{enabled:$event})"/></div><div class="setting"><span class="field-label">登录后预启动输入服务<HelpTip text="登录时提前启动后台输入服务；与系统默认选择哪个输入法是不同的设置。"/></span><CreeSwitch label="登录后预启动输入服务" :model-value="system?.autostart??false" :disabled="!system||systemBusy" @update:model-value="updateSystem('set_autostart',{enabled:$event})"/></div><small v-if="systemError" role="alert">{{systemError}}</small></div></section></template>