<script setup lang="ts">
defineProps<{modelValue:boolean,disabled?:boolean,label:string}>()
const emit=defineEmits<{(e:'update:modelValue',v:boolean):void}>()
</script><template><button class="cree-switch" type="button" role="switch" :aria-label="label" :aria-checked="modelValue" :class="{on:modelValue}" :disabled="disabled" @click="emit('update:modelValue',!modelValue)"><span/></button></template>