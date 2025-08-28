<script setup>
import { computed } from 'vue';
import { messageTimestamp } from 'shared/helpers/timeHelper';
import BaseBubble from './Base.vue';
import { useMessageContext } from '../provider.js';

const { content, createdAt, contentAttributes } = useMessageContext();

const readableTime = computed(() => {
  // Use external_created_at from content_attributes if available (from external APIs like Wallapop)
  const externalCreatedAt = contentAttributes.value?.external_created_at;
  const timeToUse = externalCreatedAt ? new Date(externalCreatedAt).getTime() : createdAt.value;
  
  return messageTimestamp(timeToUse, 'LLL d, h:mm a');
});
</script>

<template>
  <BaseBubble
    v-tooltip.top="readableTime"
    class="px-3 py-1 !rounded-xl flex min-w-0 items-center gap-2"
    data-bubble-name="activity"
  >
    <span v-dompurify-html="content" :title="content" />
  </BaseBubble>
</template>
