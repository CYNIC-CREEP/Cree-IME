<script setup lang="ts">
import {ChevronRight} from 'lucide-vue-next'

defineProps<{label:string}>()
</script>

<template>
  <button type="button" class="setting section-toggle manual-link">
    <span class="field-label"><slot/>{{label}}</span>
    <ChevronRight :size="17" aria-hidden="true"/>
  </button>
</template>

<style scoped>
/* The whole panel row receives clicks. Only its painted background is inset. */
button.setting.section-toggle.manual-link {
  width:calc(100% + 2 * var(--panel-gutter));
  margin-inline:calc(-1 * var(--panel-gutter));
  padding-inline:var(--panel-gutter);
  flex-wrap:nowrap;
  transform:none;
}
button.setting.section-toggle.manual-link::before {inset:var(--row-inset)}
button.setting.section-toggle.manual-link:not(:last-child)::after {inset-inline:var(--panel-gutter)}
.field-label {gap:12px;overflow-wrap:anywhere}
.field-label :slotted(svg) {color:var(--accent);flex:none}
</style>
