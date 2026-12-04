import {createApp} from 'vue';
import {createPinia} from 'pinia';
import App from './App';
import {uiKey} from './stores/ui';
import {useManagerStore} from './stores/pinia';
import {runtimeKey} from './services/runtime';
import {runtime} from './services/native';
import './styles/main.css';
const app=createApp(App);const pinia=createPinia();app.use(pinia);app.provide(uiKey,useManagerStore(pinia));app.provide(runtimeKey,runtime);app.mount('#app');
