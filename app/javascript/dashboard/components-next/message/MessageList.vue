<script setup>
import { defineProps, computed } from 'vue';
import { useStore } from 'vuex';
import Message from './Message.vue';
import ChannelSeparator from './ChannelSeparator.vue';
import { MESSAGE_TYPES } from './constants.js';
import { useCamelCase } from 'dashboard/composables/useTransformKeys';

/**
 * Props definition for the component
 * @typedef {Object} Props
 * @property {Array} readMessages - Array of read messages
 * @property {Array} unReadMessages - Array of unread messages
 * @property {Number} currentUserId - ID of the current user
 * @property {Boolean} isAnEmailChannel - Whether this is an email channel
 * @property {Object} inboxSupportsReplyTo - Inbox reply support configuration
 * @property {Array} messages - Array of all messages [These are not in camelcase]
 */
const props = defineProps({
  currentUserId: {
    type: Number,
    required: true,
  },
  firstUnreadId: {
    type: Number,
    default: null,
  },
  isAnEmailChannel: {
    type: Boolean,
    default: false,
  },
  inboxSupportsReplyTo: {
    type: Object,
    default: () => ({ incoming: false, outgoing: false }),
  },
  messages: {
    type: Array,
    default: () => [],
  },
});

const store = useStore();

const allMessages = computed(() => useCamelCase(props.messages, { deep: true }));

// Resolve inbox object using store or previous message as last resort
const resolveInbox = inboxId => {
  if (!inboxId) return null;
  const raw = store.getters?.['inboxes/getInbox']?.(inboxId);
  if (raw && Object.keys(raw).length) {
    const camelCased = useCamelCase(raw, { deep: true });
    // Если у нас есть API канал, добавляем api_medium из additional_attributes
    if (camelCased.channelType === 'Channel::Api' && raw.channel?.additional_attributes?.api_medium) {
      camelCased.apiMedium = raw.channel.additional_attributes.api_medium;
    }
    return camelCased;
  }
  return null;
};

// Получение apiMedium из текущего активного инбокса
const getCurrentInboxApiMedium = (inboxId) => {
  if (!inboxId) return '';
  const currentInbox = store.getters?.['inboxes/getInbox']?.(inboxId);
  if (currentInbox?.channel?.additional_attributes?.api_medium) {
    return currentInbox.channel.additional_attributes.api_medium;
  }
  if (currentInbox?.additional_attributes?.api_medium) {
    return currentInbox.additional_attributes.api_medium;
  }
  return '';
};

const enrichedMessages = computed(() => {
  const list = allMessages.value || [];
  let lastInboxObj = null;
  let lastInboxId = null;
  return list.map(m => {
    // Prefer explicit IDs on the message, then fall back to previous only when completely missing
    let inboxId =
      m.inboxId ??
      m.contentAttributes?.inboxId ??
      m.contentAttributes?.preferredInboxId ??
      m.contentAttributes?.attemptedInboxId ??
      lastInboxId;

    // Resolve inbox without incorrectly falling back to the previous message's inbox
    let inbox = null;
    if (m.inbox) {
      inbox = m.inbox;
    } else if (inboxId) {
      inbox = resolveInbox(inboxId);
    } else {
      // Only carry over the previous inbox object if the current message truly lacks an inboxId
      inbox = lastInboxObj;
    }

    // Update carry-over only if we resolved something real and have an explicit id
    if (inboxId && inbox) {
      lastInboxId = inboxId;
      lastInboxObj = inbox;
    }

    return { ...m, inboxId, inbox };
  });
});

/**
 * Determines if a message should be grouped with the next message
 * @param {Number} index - Index of the current message
 * @param {Array} searchList - Array of messages to check
 * @returns {Boolean} - Whether the message should be grouped with next
 */
const shouldGroupWithNext = (index, searchList) => {
  if (index === searchList.length - 1) return false;

  const current = searchList[index];
  const next = searchList[index + 1];

  if (next.status === 'failed') return false;

  const nextSenderId = next.senderId ?? next.sender?.id;
  const currentSenderId = current.senderId ?? current.sender?.id;
  const hasSameSender = nextSenderId === currentSenderId;

  const nextMessageType = next.messageType;
  const currentMessageType = current.messageType;

  const areBothTemplates =
    nextMessageType === MESSAGE_TYPES.TEMPLATE &&
    currentMessageType === MESSAGE_TYPES.TEMPLATE;

  if (!hasSameSender || areBothTemplates) return false;

  if (currentMessageType !== nextMessageType) return false;

  // Check if messages are in the same minute by rounding down to nearest minute
  return Math.floor(next.createdAt / 60) === Math.floor(current.createdAt / 60);
};

/**
 * Gets the message that was replied to
 * @param {Object} parentMessage - The message containing the reply reference
 * @returns {Object|null} - The message being replied to, or null if not found
 */
const getInReplyToMessage = parentMessage => {
  if (!parentMessage) return null;

  const inReplyToMessageId =
    parentMessage.contentAttributes?.inReplyTo ??
    parentMessage.content_attributes?.in_reply_to;

  if (!inReplyToMessageId) return null;

  // Find in-reply-to message in the messages prop
  const replyMessage = props.messages?.find(
    message => message.id === inReplyToMessageId
  );

  return replyMessage ? useCamelCase(replyMessage) : null;
};

/**
 * Determines if a channel separator should be shown before this message
 * @param {Number} index - Index of the current message
 * @param {Array} messageList - Array of messages to check
 * @returns {Boolean} - Whether to show channel separator
 */
const shouldShowChannelSeparator = (index, messageList) => {
  if (index === 0) return false; // Never show separator before first message
  
  const current = messageList[index];
  const previous = messageList[index - 1];
  
  // Show separator if inbox_id changes between messages
  return current.inboxId !== previous.inboxId;
};
</script>

<template>
  <ul class="px-4 bg-n-background">
    <slot name="beforeAll" />
  <template v-for="(message, index) in enrichedMessages" :key="message.id">
      <slot
        v-if="firstUnreadId && message.id === firstUnreadId"
        name="unreadBadge"
      />
      <!-- Channel Separator -->
      <ChannelSeparator
        v-if="shouldShowChannelSeparator(index, enrichedMessages)"
        :channel-type="message.inbox?.channelType || ''"
        :channel-name="message.inbox?.name || ''"
        :api-medium="message.inbox?.apiMedium || getCurrentInboxApiMedium(message.inboxId)"
      />
      <Message
        v-bind="message"
        :is-email-inbox="isAnEmailChannel"
        :in-reply-to="getInReplyToMessage(message)"
        :group-with-next="shouldGroupWithNext(index, enrichedMessages)"
        :inbox-supports-reply-to="inboxSupportsReplyTo"
        :current-user-id="currentUserId"
        data-clarity-mask="True"
      />
    </template>
    <slot name="after" />
  </ul>
</template>
