<script setup>
import { computed, ref, onMounted, watch } from 'vue';
import { useRoute } from 'vue-router';
import { useStore } from 'vuex';
import { useElementSize } from '@vueuse/core';
import BackButton from '../BackButton.vue';
import InboxName from '../InboxName.vue';
import MergedInboxNames from '../MergedInboxNames.vue';
import MoreActions from './MoreActions.vue';
import Avatar from 'next/avatar/Avatar.vue';
import SLACardLabel from './components/SLACardLabel.vue';
import Switch from 'next/switch/Switch.vue';
import { useUISettings } from 'dashboard/composables/useUISettings';
import wootConstants from 'dashboard/constants/globals';
import { conversationListPageURL } from 'dashboard/helper/URLHelper';
import { snoozedReopenTime } from 'dashboard/helper/snoozeHelpers';
import { useInbox } from 'dashboard/composables/useInbox';
import { useI18n } from 'vue-i18n';
import Button from 'shared/components/Button.vue';

const props = defineProps({
  chat: {
    type: Object,
    default: () => ({}),
  },
  showBackButton: {
    type: Boolean,
    default: false,
  },
});

const { t } = useI18n();
const store = useStore();
const { uiSettings, updateUISettings } = useUISettings();
const route = useRoute();
const conversationHeader = ref(null);
const { width } = useElementSize(conversationHeader);
const { isAWebWidgetInbox } = useInbox();

const currentChat = computed(() => store.getters.getSelectedChat);
const accountId = computed(() => store.getters.getCurrentAccountId);

const chatMetadata = computed(() => props.chat.meta);

const backButtonUrl = computed(() => {
  const {
    params: { inbox_id: inboxId, label, teamId, id: customViewId },
    name,
  } = route;

  const conversationTypeMap = {
    conversation_through_mentions: 'mention',
    conversation_through_unattended: 'unattended',
  };
  return conversationListPageURL({
    accountId: accountId.value,
    inboxId,
    label,
    teamId,
    conversationType: conversationTypeMap[name],
    customViewId,
  });
});

const isHMACVerified = computed(() => {
  if (!isAWebWidgetInbox.value) {
    return true;
  }
  return chatMetadata.value.hmac_verified;
});

const currentContact = computed(() =>
  store.getters['contacts/getContact'](props.chat.meta.sender.id)
);

const isSnoozed = computed(
  () => currentChat.value.status === wootConstants.STATUS_TYPE.SNOOZED
);

const snoozedDisplayText = computed(() => {
  const { snoozed_until: snoozedUntil } = currentChat.value;
  if (snoozedUntil) {
    return `${t('CONVERSATION.HEADER.SNOOZED_UNTIL')} ${snoozedReopenTime(snoozedUntil)}`;
  }
  return t('CONVERSATION.HEADER.SNOOZED_UNTIL_NEXT_REPLY');
});

const inbox = computed(() => {
  const { inbox_id: inboxId } = props.chat;
  return store.getters['inboxes/getInbox'](inboxId);
});

const hasMultipleInboxes = computed(
  () => store.getters['inboxes/getInboxes'].length > 1
);

const hasSlaPolicyId = computed(() => props.chat?.sla_policy_id);

// Support for merged conversations
const isMergedConversation = computed(() => {
  return props.chat?.meta?.is_merged || false;
});

const mergedChannels = computed(() => {
  if (isMergedConversation.value && props.chat?.meta?.all_channels) {
    return props.chat.meta.all_channels;
  }
  return [];
});

// Resolve full inbox objects for merged channels to ensure proper custom icons
const mergedInboxes = computed(() => {
  return mergedChannels.value.map(ch => {
    const inbox = store.getters['inboxes/getInbox']?.(ch.id);
    return inbox || ch;
  });
});

// UI: language toggle (ru vs original)
const showRussianLocal = ref(false);
const isTranslatingAll = ref(false);

// Get the auto-translate status for current conversation
const conversationAutoTranslateStatus = computed(() => {
  if (!currentChat.value?.id) return false;
  return store.getters['getConversationAutoTranslateStatus'](currentChat.value.id);
});

onMounted(() => {
  // Use conversation-specific setting instead of global UI setting
  showRussianLocal.value = conversationAutoTranslateStatus.value;
});

watch(conversationAutoTranslateStatus, (newStatus) => {
  showRussianLocal.value = newStatus;
});

// Also watch for conversation changes to update the toggle status
watch(() => currentChat.value?.id, () => {
  if (currentChat.value?.id) {
    showRussianLocal.value = conversationAutoTranslateStatus.value;
  }
});

// Also watch for preferred inbox changes in merged conversations to keep the toggle in sync
watch(() => currentChat.value?.preferred_inbox_id, () => {
  if (currentChat.value?.id) {
    showRussianLocal.value = conversationAutoTranslateStatus.value;
  }
});

// Also watch for preferred inbox changes in merged conversations so the toggle stays in sync
watch(() => currentChat.value?.preferred_inbox_id, () => {
  if (currentChat.value?.id) {
    showRussianLocal.value = conversationAutoTranslateStatus.value;
  }
});

const onToggleRussian = async val => {
  showRussianLocal.value = val;
  
  // Save the setting for this specific conversation
  if (currentChat.value?.id) {
    try {
      await store.dispatch('setConversationAutoTranslate', {
        conversationId: currentChat.value.id,
        autoTranslateEnabled: val
      });
    } catch (error) {
      // Handle error silently for now
    }
  }
};

const onTranslateAll = async () => {
  if (!currentChat.value?.id || isTranslatingAll.value) return;
  
  isTranslatingAll.value = true;
  
  try {
    // Get all messages in the conversation
    const conversation = store.getters.getSelectedChat;
    if (!conversation || !conversation.messages) {
      return;
    }

    const messages = conversation.messages || [];

    // Filter messages that need translation (non-private, with content, no Russian translation)
    const messagesToTranslate = messages.filter(message => {
      const isPrivate = message.private === true;
      const hasContent = typeof message.content === 'string' && message.content.trim().length > 0;
      const hasRussianTranslation = message.translations && message.translations.ru;
      
      return !isPrivate && hasContent && !hasRussianTranslation;
    });

    if (messagesToTranslate.length === 0) {
      return;
    }

    // Translate each message one by one using the same method as context menu
    for (const message of messagesToTranslate) {
      try {
        const result = await store.dispatch('translateMessage', {
          conversationId: currentChat.value.id,
          messageId: message.id,
          targetLanguage: 'ru',
        });
        
        // Small delay between translations to avoid overwhelming the API
        await new Promise(resolve => setTimeout(resolve, 500));
      } catch (error) {
        console.error(`Failed to translate message ${message.id}:`, error);
      }
    }

  } catch (error) {
    console.error('Translation failed:', error);
  } finally {
    isTranslatingAll.value = false;
  }
};
</script>

<template>
  <div
    ref="conversationHeader"
    class="flex flex-col gap-3 items-center justify-between flex-1 w-full min-w-0 xl:flex-row px-3 py-2 border-b bg-n-background border-n-weak h-24 xl:h-12"
  >
    <div
      class="flex items-center justify-start w-full xl:w-auto max-w-full min-w-0 xl:flex-1"
    >
      <BackButton
        v-if="showBackButton"
        :back-url="backButtonUrl"
        class="ltr:mr-2 rtl:ml-2"
      />
      <Avatar
        :name="currentContact.name"
        :src="currentContact.thumbnail"
        :size="32"
        :status="currentContact.availability_status"
        hide-offline-status
        rounded-full
      />
      <div
        class="flex flex-col items-start min-w-0 ml-2 overflow-hidden rtl:ml-0 rtl:mr-2"
      >
        <div class="flex flex-row items-center max-w-full gap-1 p-0 m-0">
          <span
            class="text-sm font-medium truncate leading-tight text-n-slate-12"
          >
            {{ currentContact.name }}
          </span>
          <fluent-icon
            v-if="!isHMACVerified"
            v-tooltip="$t('CONVERSATION.UNVERIFIED_SESSION')"
            size="14"
            class="text-n-amber-10 my-0 mx-0 min-w-[14px] flex-shrink-0"
            icon="warning"
          />
        </div>

        <div
          class="flex items-center gap-2 overflow-hidden text-xs conversation--header--actions text-ellipsis whitespace-nowrap"
        >
          <MergedInboxNames
            v-if="hasMultipleInboxes && isMergedConversation && mergedChannels.length > 0"
            :channels="mergedChannels"
            class="!mx-0"
          />
          <InboxName 
            v-else-if="hasMultipleInboxes && !isMergedConversation" 
            :inbox="inbox" 
            class="!mx-0" 
          />
          <span v-if="isSnoozed" class="font-medium text-n-amber-10">
            {{ snoozedDisplayText }}
          </span>
        </div>
      </div>
    </div>
    <div
      class="flex flex-row items-center justify-start xl:justify-end flex-shrink-0 gap-2 w-full xl:w-auto header-actions-wrap"
    >
      <SLACardLabel
        v-if="hasSlaPolicyId"
        :chat="chat"
        show-extended-info
        :parent-width="width"
        class="hidden md:flex"
      />
      <MoreActions :conversation-id="currentChat.id" />
      <div class="flex items-center gap-2">
        <span class="text-xs text-n-slate-11">RU</span>
        <Switch
          id="ru-translation-toggle"
          v-model="showRussianLocal"
          class="flex-shrink-0"
          @change="onToggleRussian"
        />
        <Button
          :disabled="isTranslatingAll || !currentChat.id"
          @click="onTranslateAll"
          class="!px-0 !py-0"
          v-tooltip="isTranslatingAll ? 'Переводим...' : 'Перевести все'"
        >
          <fluent-icon 
            :icon="isTranslatingAll ? 'arrow-clockwise' : 'globe'" 
            size="16" 
            :class="{ 'animate-spin': isTranslatingAll }"
          />
        </Button>
      </div>
    </div>
  </div>
</template>
