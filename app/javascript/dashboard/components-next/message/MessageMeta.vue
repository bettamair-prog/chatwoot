<script setup>
import { computed } from 'vue';
import { messageTimestamp } from 'shared/helpers/timeHelper';
import MessageStatus from './MessageStatus.vue';
import { useInbox } from 'dashboard/composables/useInbox';
import { useMessageContext } from './provider.js';

import { MESSAGE_STATUS, MESSAGE_TYPES } from './constants';

const {
  isAFacebookInbox,
  isALineChannel,
  isAPIInbox,
  isASmsInbox,
  isATelegramChannel,
  isATwilioChannel,
  isAWebWidgetInbox,
  isAWhatsAppChannel,
  isAnEmailChannel,
  isAnInstagramChannel,
} = useInbox();

const {
  status,
  isPrivate,
  createdAt,
  sourceId,
  messageType,
  contentAttributes,
} = useMessageContext();

const readableTime = computed(() => {
  // Use external_created_at from content_attributes if available (from external APIs like Wallapop)
  const externalCreatedAt = contentAttributes.value?.external_created_at;
  const timeToUse = externalCreatedAt ? new Date(externalCreatedAt).getTime() : createdAt.value;
  
  return messageTimestamp(timeToUse, 'LLL d, HH:mm:ss');
});

const showStatusIndicator = computed(() => {
  if (isPrivate.value) return false;
  // Don't show status for failed messages, we already show error message
  if (status.value === MESSAGE_STATUS.FAILED) return false;
  // Don't show status for deleted messages
  if (contentAttributes.value?.deleted) return false;

  if (messageType.value === MESSAGE_TYPES.OUTGOING) return true;
  if (messageType.value === MESSAGE_TYPES.TEMPLATE) return true;

  return false;
});

const isSent = computed(() => {
  if (!showStatusIndicator.value) return false;

  // Messages will be marked as sent for the Email channel if they have a source ID.
  if (isAnEmailChannel.value) return !!sourceId.value;

  // For API inboxes: consider messages "sent" once backend reports SENT,
  // even if source_id isn't present yet. This avoids getting stuck on
  // Processing while the provider message id is pending.
  if (isAPIInbox.value) return status.value === MESSAGE_STATUS.SENT;

  if (
    isAWhatsAppChannel.value ||
    isATwilioChannel.value ||
    isAFacebookInbox.value ||
    isASmsInbox.value ||
    isATelegramChannel.value ||
    isAnInstagramChannel.value
  ) {
    return sourceId.value && status.value === MESSAGE_STATUS.SENT;
  }

  // All messages will be mark as sent for the Line channel, as there is no source ID.
  if (isALineChannel.value) return true;

  return false;
});

const isDelivered = computed(() => {
  if (!showStatusIndicator.value) return false;

  // For API inboxes, trust the backend status without requiring source_id
  // since the backend should only set DELIVERED when it receives confirmation
  if (isAPIInbox.value) {
    return status.value === MESSAGE_STATUS.DELIVERED;
  }

  if (
    isAWhatsAppChannel.value ||
    isATwilioChannel.value ||
    isASmsInbox.value ||
    isAFacebookInbox.value
  ) {
    return sourceId.value && status.value === MESSAGE_STATUS.DELIVERED;
  }
  // For Web Widget inbox, consider messages delivered once they are sent.
  if (isAWebWidgetInbox.value) {
    // Treat both SENT and DELIVERED as delivered for these channels
    return (
      status.value === MESSAGE_STATUS.SENT ||
      status.value === MESSAGE_STATUS.DELIVERED
    );
  }
  if (isALineChannel.value) {
    return status.value === MESSAGE_STATUS.DELIVERED;
  }

  return false;
});

const isRead = computed(() => {
  if (!showStatusIndicator.value) return false;

  // For API inboxes, trust the backend status without requiring source_id
  if (isAPIInbox.value) {
    return status.value === MESSAGE_STATUS.READ;
  }

  if (
    isAWhatsAppChannel.value ||
    isATwilioChannel.value ||
    isAFacebookInbox.value ||
    isAnInstagramChannel.value
  ) {
    return sourceId.value && status.value === MESSAGE_STATUS.READ;
  }

  if (isAWebWidgetInbox.value) {
    return status.value === MESSAGE_STATUS.READ;
  }

  return false;
});

const statusToShow = computed(() => {
  // For Web Widget inbox, we consider messages as delivered once sent
  // and keep showing the final server-provided states without falling back.
  if (isAWebWidgetInbox.value) {
    if (status.value === MESSAGE_STATUS.READ) return MESSAGE_STATUS.READ;
    if (
      status.value === MESSAGE_STATUS.DELIVERED ||
      status.value === MESSAGE_STATUS.SENT
    )
      return MESSAGE_STATUS.DELIVERED;
    return MESSAGE_STATUS.PROGRESS;
  }

  if (isRead.value) return MESSAGE_STATUS.READ;
  if (isDelivered.value) return MESSAGE_STATUS.DELIVERED;
  if (isSent.value) return MESSAGE_STATUS.SENT;

  return MESSAGE_STATUS.PROGRESS;
});
</script>

<template>
  <div class="text-xs flex items-center gap-1.5">
    <MessageStatus v-if="showStatusIndicator" :status="statusToShow" />
    <div class="inline">
      <time class="inline">{{ readableTime }}</time>
    </div>
  </div>
</template>
`
