<script>
import { getInboxClassByType } from 'dashboard/helper/inbox';

export default {
  props: {
    channels: {
      type: Array,
      default: () => [],
    },
  },
  computed: {
    channelNames() {
  // Display channel names separated by a single space (no commas)
  return this.channels.map(channel => channel.name).join(' ');
    },
    primaryChannelIcon() {
      if (this.channels.length > 0) {
        const { channel_type: type } = this.channels[0];
        return getInboxClassByType(type);
      }
      return 'chat';
    },
  },
};
</script>

<template>
  <div
    class="merged-inbox--name inline-flex items-center py-0.5 px-0 leading-3 whitespace-nowrap bg-none text-n-slate-11 text-xs my-0 mx-2.5"
  >
    <fluent-icon
      class="mr-0.5 rtl:ml-0.5 rtl:mr-0"
      :icon="primaryChannelIcon"
      size="12"
    />
    <span class="merged-channels-text">{{ channelNames }}</span>
  </div>
</template>

<style scoped>
.merged-channels-text {
  max-width: 120px;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

/* removed count badge per UI requirement */
</style>
