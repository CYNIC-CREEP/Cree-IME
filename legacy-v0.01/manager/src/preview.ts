// Offline preview shares the actual Vue components; no native IPC or Pinia dependency.
import {createApp,reactive} from 'vue';
import App from './App';
import {uiKey,defaultState} from './stores/ui';
import {runtimeKey,browserRuntime} from './services/runtime';
createApp(App).provide(uiKey,reactive(defaultState())).provide(runtimeKey,browserRuntime).mount('#app');
