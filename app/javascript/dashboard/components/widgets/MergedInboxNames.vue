<script>
import { getInboxClassByType } from 'dashboard/helper/inbox';

export default {
  props: {
    channels: {
      type: Array,
      required: true,
    },
  },
  computed: {
    formattedChannels() {
      return this.channels.map(channel => ({
        ...channel,
        computedInboxClass: this.getInboxClass(channel),
      }));
    },
  },
  methods: {
    getInboxClass(channel) {
      const { channel_type: type } = channel;
      return getInboxClassByType(type);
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
        <fluent-icon
          class="mr-0.5 rtl:ml-0.5 rtl:mr-0"
          :icon="channel.computedInboxClass"
          size="12"
        />
        {{ channel.name }}
      </div>
  <!-- No comma separator between channel names per UI requirement -->
    </template>
  </div>
</template>