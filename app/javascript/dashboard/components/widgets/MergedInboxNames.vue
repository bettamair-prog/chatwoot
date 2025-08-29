<script>
import ChannelIcon from 'dashboard/components-next/icon/ChannelIcon.vue';
import { useStore } from 'vuex';

export default {
  components: { ChannelIcon },
  props: {
    channels: {
      type: Array,
      required: true,
    },
  },
  setup() {
    const store = useStore();
    return { store };
  },
  computed: {
    formattedChannels() {
      // Resolve full inbox objects to ensure custom API medium icons (e.g., WhatsApp, Wallapop)
      return (this.channels || []).map(channel => {
        const inbox = this.store.getters['inboxes/getInbox']?.(channel.id);
        return {
          ...channel,
          resolvedInbox: inbox || channel,
        };
      });
    },
  },
};
</script>

<template>
  <div class="merged-inbox-names inline-flex items-center">
    <template v-for="(channel, index) in formattedChannels" :key="channel.id">
      <div
        class="inbox--name inline-flex items-center py-0.5 px-0 leading-3 whitespace-nowrap bg-none text-n-slate-11 text-xs my-0 mx-1"
      >
        <ChannelIcon
          :inbox="channel.resolvedInbox"
          class="size-3 mr-0.5 rtl:ml-0.5 rtl:mr-0 flex-shrink-0"
        />
        {{ channel.name }}
      </div>
      <!-- No comma separator between channel names per UI requirement -->
    </template>
  </div>
</template>