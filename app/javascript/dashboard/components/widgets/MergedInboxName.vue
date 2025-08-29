<script>
import ChannelIcon from 'dashboard/components-next/icon/ChannelIcon.vue';
import { useStore } from 'vuex';

export default {
  components: { ChannelIcon },
  props: {
    channels: {
      type: Array,
      default: () => [],
    },
  },
  setup() {
    const store = useStore();
    return { store };
  },
  computed: {
    channelNames() {
      // Display channel names separated by a single space (no commas)
      return this.channels.map(channel => channel.name).join(' ');
    },
    // Prefer the first channel's actual inbox object from the store for accurate icon (incl. custom mediums)
    primaryInbox() {
      if (!this.channels?.length) return {};
      const first = this.channels[0];
      const byId = this.store.getters['inboxes/getInbox']?.(first.id);
      return byId || first;
    },
  },
};
</script>

<template>
  <div
    class="merged-inbox--name inline-flex items-center py-0.5 px-0 leading-3 whitespace-nowrap bg-none text-n-slate-11 text-xs my-0 mx-0"
  >
    <ChannelIcon
      :inbox="primaryInbox"
      class="size-3 mr-0.5 rtl:ml-0.5 rtl:mr-0 flex-shrink-0"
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
