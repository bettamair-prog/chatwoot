<script setup>
import { computed, watch } from 'vue';
import { useStore } from 'vuex';
import BaseBubble from 'next/message/bubbles/Base.vue';
import FormattedContent from './FormattedContent.vue';
import AttachmentChips from 'next/message/chips/AttachmentChips.vue';
import TranslationToggle from 'dashboard/components-next/message/TranslationToggle.vue';
import { MESSAGE_TYPES } from '../../constants';
import { useMessageContext } from '../../provider.js';
import { useTranslations } from 'dashboard/composables/useTranslations';

const { content, attachments, contentAttributes, messageType, conversationId } =
  useMessageContext();

const store = useStore();

const { hasTranslations, translationContent } =
  useTranslations(contentAttributes);

// Use conversation-specific auto-translate setting instead of global UI setting
const conversationAutoTranslateStatus = computed(() => {
  if (!conversationId?.value) return false;
  return store.getters['getConversationAutoTranslateStatus'](conversationId.value);
});

const renderContent = computed(() => {
  // If auto-translate is enabled for this conversation and translations exist, show translated
  if (conversationAutoTranslateStatus.value && hasTranslations.value) {
    return translationContent.value;
  }
  // Otherwise show original
  return content.value;
});

const isTemplate = computed(() => {
  return messageType.value === MESSAGE_TYPES.TEMPLATE;
});

const isEmpty = computed(() => {
  return !content.value && !attachments.value?.length;
});

const showTranslationIndicator = computed(() => {
  return conversationAutoTranslateStatus.value && hasTranslations.value && translationContent.value;
});
</script>

<template>
  <BaseBubble class="px-4 py-3 relative" data-bubble-name="text">
    <!-- Tiny translation indicator -->
    <span
      v-if="hasTranslations && !conversationAutoTranslateStatus"
      class="absolute -top-1 -right-1 bg-n-slate-12/80 text-white rounded-full p-[2px] shadow-sm"
      style="line-height:0"
      title="Translation available"
    >
      <svg
        xmlns="http://www.w3.org/2000/svg"
        viewBox="0 0 24 24"
        width="10"
        height="10"
        fill="currentColor"
      >
        <path d="M12.87 15.07L10.33 12.5l-.06-.06a8.38 8.38 0 002.17-3.72H15V7h-4.5V5h-2v2H4v1.72h6.26a6.36 6.36 0 01-1.58 2.79 6.5 6.5 0 01-2.14-2.79H4.5a8.48 8.48 0 002.62 3.95l-4.19 4.2L4 18l4-4 2.91 2.91.96-1.84z" />
        <path d="M20.5 10h-2l-4.5 9h2l1.12-2.25h4.75L22 19h2l-3.5-9zm-2.62 5.25L19.5 12l1.62 3.25h-3.24z" />
      </svg>
    </span>
    <div class="gap-3 flex flex-col">
      <span v-if="isEmpty" class="text-n-slate-11">
        {{ $t('CONVERSATION.NO_CONTENT') }}
      </span>
      <FormattedContent v-if="renderContent" :content="renderContent" />

      <AttachmentChips :attachments="attachments" class="gap-2" />
      <template v-if="isTemplate">
        <div
          v-if="contentAttributes.submittedEmail"
          class="px-2 py-1 rounded-lg bg-n-alpha-3"
        >
          {{ contentAttributes.submittedEmail }}
        </div>
      </template>
    </div>
  </BaseBubble>
</template>

<style>
p:last-child {
  margin-bottom: 0;
}
</style>
