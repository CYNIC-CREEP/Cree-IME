<script setup lang="ts">
import {FolderOpen,SlidersHorizontal,BookOpen,RefreshCw} from 'lucide-vue-next'
import {act,status,isNative,busy,applySettings} from '../services/native'
import {useUI} from '../stores/ui'
import {displayVersion} from '../services/version'
const ui=useUI()
</script><template><section class="page"><h1>首页</h1><div class="hero"><span class="brand-icon hero-icon">Cree</span><div><h2>Cree IME</h2><small>{{displayVersion}} Beta · 万象拼音</small></div><span class="dot" :class="{online:status?.installed}"></span></div><div class="tiles"><button @click="ui.page='appearance'"><SlidersHorizontal/><span>外观</span></button><button @click="ui.page='phrases'"><BookOpen/><span>指南</span></button><button :disabled="!isNative||busy" @click="act('open_user_dir')"><FolderOpen/><span>用户目录</span></button><button :disabled="!isNative||busy" title="自动选择轻量更新或完整部署；无变化时跳过" @click="applySettings()"><RefreshCw/><span>应用配置</span></button></div></section></template>