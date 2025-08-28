<script setup>
<<<<<<< HEAD
import { computed } from 'vue';
=======
import { toRef } from 'vue';
>>>>>>> v4.5.0
import { useChannelIcon } from './provider';
import Icon from 'next/icon/Icon.vue';

// Preload custom icons for API mediums to keep consistency with ChannelSeparator
import whatsappIcon from 'dashboard/assets/images/inboxes/whatsapp.webp';
import wallapopIcon from 'dashboard/assets/images/inboxes/wallapop.webp';

const props = defineProps({
  inbox: {
    type: Object,
    required: true,
  },
});

<<<<<<< HEAD
const channelIcon = useChannelIcon(props.inbox);

const customIconUrl = computed(() => {
  try {
    if (props.inbox?.channel_type !== 'Channel::Api') return null;
    const medium = props.inbox?.additional_attributes?.api_medium || '';
    if (medium === 'whatsapp') return whatsappIcon;
    if (medium === 'wallapop') return wallapopIcon;
    return null;
  } catch (_) {
    return null;
  }
});
=======
const channelIcon = useChannelIcon(toRef(props, 'inbox'));
>>>>>>> v4.5.0
</script>

<template>
  <img
    v-if="customIconUrl"
    :src="customIconUrl"
    :alt="props.inbox?.name || 'channel'"
    class="inline-block object-contain"
    draggable="false"
  />
  <Icon v-else :icon="channelIcon" />
</template>
