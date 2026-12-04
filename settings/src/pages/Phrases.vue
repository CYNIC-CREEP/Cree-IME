<script setup lang="ts">
import {computed,ref} from 'vue'
import {Copy,Search,X} from 'lucide-vue-next'
import {catalog,notice,error,isNative} from '../services/native'
import {invoke} from '@tauri-apps/api/core'
const query=ref(''),group=ref('全部'),limit=ref(20)
const groups=['全部',...new Set(catalog.map(p=>p.group))]
const filtered=computed(()=>catalog.filter(p=>(group.value==='全部'||p.group===group.value)&&[p.code,p.value,p.rime_text,p.group].some(v=>v.toLowerCase().includes(query.value.trim().toLowerCase()))))
async function copy(value:string){try{if(isNative)await invoke('copy_phrase',{value});else await navigator.clipboard.writeText(value);notice.value='已复制'}catch(e){error.value=String(e)}}
</script><template><section class="page"><div class="page-heading"><h1>快捷短语</h1><small>{{filtered.length}} / {{catalog.length}}</small></div><div class="search"><Search :size="18"/><input v-model="query" placeholder="搜索编码或内容" @input="limit=20"/><button v-if="query" aria-label="清空搜索" @click="query=''"><X :size="16"/></button></div><div class="chips"><button v-for="g in groups" :key="g" :class="{selected:group===g}" @click="group=g;limit=20">{{g}}</button></div><div class="panel phrase-list"><div v-for="(p,i) in filtered.slice(0,limit)" :key="i" class="phrase-row"><code>{{p.code}}</code><span class="phrase-value" :title="p.value">{{p.value}}</span><button class="icon-button" title="复制内容" aria-label="复制内容" @click="copy(p.value)"><Copy :size="17"/></button></div><p v-if="!filtered.length" class="empty">没有匹配结果</p><button v-if="filtered.length>limit" class="more" @click="limit+=20">显示更多</button></div></section></template>