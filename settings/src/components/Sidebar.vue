<script setup lang="ts">
import {Home,Palette,Keyboard,LibraryBig,Braces,AppWindow,Info,PanelLeftClose,PanelLeftOpen,Download} from 'lucide-vue-next'
import {useUI,type Page} from '../stores/ui'
import {modelBusy,modelPercent,progress} from '../services/model'
import {displayVersion} from '../services/version'
const ui=useUI()
function showModel(){ui.page='lexicon';window.dispatchEvent(new Event('cree-show-model'))}
const nav=[{id:'home',label:'首页',icon:Home},{id:'appearance',label:'外观',icon:Palette},{id:'input',label:'输入',icon:Keyboard},{id:'lexicon',label:'词库',icon:LibraryBig},{id:'phrases',label:'指南',icon:Braces},{id:'rules',label:'规则',icon:AppWindow},{id:'about',label:'关于',icon:Info}] as const
</script>
<template><aside :class="{collapsed:ui.collapsed}"><div class="brand"><span class="brand-icon">Cree</span><strong v-if="!ui.collapsed">{{displayVersion}}</strong></div><nav><button v-for="n in nav" :key="n.id" :class="{active:ui.page===n.id}" :title="ui.collapsed?n.label:undefined" :aria-label="n.label" @click="ui.page=n.id as Page"><component :is="n.icon" :size="19"/><span v-if="!ui.collapsed">{{n.label}}</span></button></nav><button v-if="modelBusy||progress.phase==='paused'" class="sidebar-task" aria-label="查看模型任务" title="查看模型任务（完成或取消后可关闭设置）" @click="showModel"><Download :size="18"/><span v-if="!ui.collapsed">{{progress.phase==='downloading'||progress.phase==='paused'?modelPercent.toFixed(0)+'%':'模型任务'}}</span></button><button class="collapse" title="折叠侧栏" aria-label="折叠侧栏" @click="ui.toggle"><component :is="ui.collapsed?PanelLeftOpen:PanelLeftClose" :size="19"/><span v-if="!ui.collapsed">折叠</span></button></aside></template>