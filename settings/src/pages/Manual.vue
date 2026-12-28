<script setup lang="ts">
import {computed,nextTick,onMounted,ref,shallowRef} from 'vue'
import {
  AppWindow,ArrowLeft,BookOpen,ChevronRight,ContactRound,Keyboard,Languages,
  LibraryBig,MessageSquareText,MousePointerClick,Search,Smile,Stethoscope,X
} from 'lucide-vue-next'
import ManualLink from '../components/ManualLink.vue'
import {manual,searchManual,type ManualSection,type ManualTopic} from '../services/manual'

const emit=defineEmits<{close:[]}>()
const icons={
  start:BookOpen,names:ContactRound,typing:MousePointerClick,mixed:Languages,
  expressions:Smile,phrases:MessageSquareText,words:LibraryBig,
  apps:AppWindow,keys:Keyboard,help:Stethoscope
}
const index=ref('')
const search=ref<HTMLInputElement>()
const heading=ref<HTMLHeadingElement>()
const section=shallowRef<ManualSection>()
const detail=shallowRef<{section:ManualSection,topic:ManualTopic}>()
const results=computed(()=>searchManual(index.value))
const parentLabel=computed(()=>detail.value?(section.value?.title??'搜索结果'):(section.value?'使用手册':'关于'))
const title=computed(()=>detail.value?.topic.title??section.value?.title??'使用手册')
const positions:{top:number,focus:string}[]=[]

function remember(){
  positions.push({top:document.querySelector('main')?.scrollTop??0,focus:document.activeElement?.id??''})
}
async function reveal(position?:{top:number,focus:string}){
  await nextTick()
  document.querySelector('main')?.scrollTo({top:position?.top??0})
  const target=(position?.focus && document.getElementById(position.focus))||heading.value
  target?.focus({preventScroll:true})
}
function enter(group:ManualSection){
  remember()
  section.value=group
  void reveal()
}
function read(group:ManualSection,topic:ManualTopic){
  remember()
  detail.value={section:manual.find(s=>s.id===group.id)??group,topic}
  void reveal()
}
function back(){
  if(detail.value)detail.value=undefined
  else if(section.value)section.value=undefined
  else {emit('close');return}
  void reveal(positions.pop())
}
function contents(){
  section.value=undefined
  detail.value=undefined
  index.value=''
  positions.length=0
  void reveal()
}
function parent(){
  if(!detail.value)return
  if(section.value){back();return}
  const group=detail.value.section
  detail.value=undefined
  index.value=''
  positions.splice(0,positions.length,{top:0,focus:'manual-'+group.id})
  section.value=group
  void reveal()
}
function clear(){
  index.value=''
  search.value?.focus()
}
function key(event:KeyboardEvent){
  if(event.isComposing||event.keyCode===229||event.defaultPrevented)return
  if(event.key==='Escape'){
    event.preventDefault()
    if(!section.value&&!detail.value&&index.value)clear()
    else back()
  }else if(event.key==='Enter'&&event.target===search.value&&index.value.trim()&&results.value.length){
    event.preventDefault()
    const group=results.value[0]
    read(group,group.topics[0])
  }
}
onMounted(()=>void reveal())
</script>

<template>
  <section class="manual" aria-labelledby="manual-title" @keydown="key">
    <header class="manual-header">
      <button class="manual-back" type="button" :aria-label="'返回'+parentLabel" :title="'返回'+parentLabel" @click="back">
        <ArrowLeft :size="18" aria-hidden="true"/>
      </button>
      <div class="manual-path">
        <div v-if="section||detail" class="manual-crumbs">
          <button type="button" @click="contents">使用手册</button>
          <template v-if="detail">
            <ChevronRight :size="13" aria-hidden="true"/>
            <button type="button" @click="parent">{{detail.section.title}}</button>
          </template>
        </div>
        <h1 ref="heading" id="manual-title" tabindex="-1">{{title}}</h1>
      </div>
    </header>
    <article v-if="detail" aria-labelledby="manual-title">
      <p v-if="detail.topic.where" class="manual-where">{{detail.topic.where}}</p>
      <p v-if="detail.topic.intro" class="manual-intro">{{detail.topic.intro}}</p>
      <div class="panel manual-table">
        <table aria-labelledby="manual-title">
          <thead>
            <tr>
              <th scope="col">{{detail.topic.head?.[0]??'想做什么'}}</th>
              <th scope="col">{{detail.topic.head?.[1]??'怎么做'}}</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="row in detail.topic.rows" :key="row[0]">
              <th scope="row">{{row[0]}}</th>
              <td>{{row[1]}}</td>
            </tr>
          </tbody>
        </table>
      </div>
      <p v-if="detail.topic.tip" class="manual-tip">{{detail.topic.tip}}</p>
    </article>
    <div v-else-if="section" class="panel">
      <ManualLink v-for="topic in section.topics" :id="'topic-'+topic.id" :key="topic.id"
        :label="topic.title" @click="read(section,topic)"/>
    </div>
    <template v-else>
      <div class="search manual-search">
        <Search :size="17" aria-hidden="true"/>
        <input ref="search" id="manual-search" v-model="index" aria-label="搜索使用手册"
          maxlength="80" autocomplete="off" spellcheck="false" placeholder="搜索功能或快捷键，例如 姓名、/bq"/>
        <button v-if="index" type="button" aria-label="清空搜索" @click="clear"><X :size="16"/></button>
      </div>
      <div v-if="!index.trim()" class="manual-grid">
        <div v-for="group in manual" :key="group.id" class="panel">
          <ManualLink :id="'manual-'+group.id" :label="group.title" @click="enter(group)">
            <component :is="icons[group.id]" :size="19" aria-hidden="true"/>
          </ManualLink>
        </div>
      </div>
      <template v-else>
        <section v-for="group in results" :key="group.id">
          <h2 class="section-label">{{group.title}}</h2>
          <div class="panel">
            <ManualLink v-for="topic in group.topics" :id="'topic-'+topic.id" :key="topic.id"
              :label="topic.title" @click="read(group,topic)"/>
          </div>
        </section>
        <p v-if="!results.length" role="status" class="empty">没有找到相关用法，换个词试试。</p>
      </template>
    </template>
  </section>
</template>

<style scoped>
.manual-header {
  position:sticky;top:0;z-index:3;
  display:flex;align-items:center;gap:12px;
  background:var(--bg);box-shadow:0 -40px var(--bg),0 8px var(--bg);margin-bottom:20px;
}
.manual-header h1 {margin:0;line-height:1.4;overflow-wrap:anywhere;outline:none}
.manual-path {min-width:0}
.manual button,.manual button:not(:disabled):hover {transform:none}
.manual-back {
  display:grid;place-items:center;flex:none;width:38px;height:38px;
  background:var(--paper);border:1px solid var(--line);border-radius:50%;
}
.manual-crumbs,.manual-crumbs button {display:flex;align-items:center}
.manual-crumbs {gap:2px;color:var(--accent);font-size:13px;margin:0 0 2px -5px}
.manual-crumbs button {padding:3px 5px}
.manual-search {height:46px;margin-bottom:18px}
.manual-search button {display:grid;place-items:center;width:30px;height:30px;margin-right:-7px}
.manual-grid {display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:12px}
.manual-grid .panel {margin:0;min-width:0}
.manual-grid .manual-link {min-height:64px}
.manual-where {color:var(--accent);font-size:14px;margin:0 0 14px;overflow-wrap:anywhere}
.manual-intro,.manual-tip {line-height:1.7;margin:0 0 14px;overflow-wrap:anywhere}
.manual-tip {margin:14px 0 0;font-size:13px}
.manual-table {margin:0}
.manual-table table {width:100%;table-layout:fixed;border-collapse:collapse;text-align:left;line-height:1.65}
.manual-table th,.manual-table td {text-align:left;vertical-align:middle;overflow-wrap:anywhere;padding:14px 0}
.manual-table th:first-child {width:35%;padding-right:16px}
.manual-table thead th {font-weight:600;color:var(--accent);font-size:13px}
.manual-table tbody th {font-weight:500}
.manual-table tbody tr {border-top:1px solid var(--line)}
@media (max-width:660px) {
  .manual-grid {grid-template-columns:1fr;gap:10px}
  .manual-grid .manual-link {min-height:60px}
  .manual-header h1 {font-size:22px}
  .manual-table th:first-child {padding-right:10px;width:36%}
}
</style>
