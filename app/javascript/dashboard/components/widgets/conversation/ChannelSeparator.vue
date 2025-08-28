<template>
  <div class="channel-separator">
    <div class="separator-line"></div>
    <div class="channel-badge">
      <div class="channel-icon">
        <i :class="channelIconClass"></i>
      </div>
      <span class="channel-name">{{ channelName }}</span>
    </div>
    <div class="separator-line"></div>
  </div>
</template>

<script>
export default {
  name: 'ChannelSeparator',
  props: {
    channelType: {
      type: String,
      required: true,
    },
    channelName: {
      type: String,
      required: true,
    },
  },
  computed: {
    channelIconClass() {
      const iconMap = {
        'Channel::WebWidget': 'ri-chat-3-line',
        'Channel::WhatsApp': 'ri-whatsapp-line',
        'Channel::Facebook': 'ri-facebook-line',
        'Channel::Instagram': 'ri-instagram-line',
        'Channel::TwitterProfile': 'ri-twitter-line',
        'Channel::Telegram': 'ri-telegram-line',
        'Channel::Line': 'ri-line-line',
        'Channel::Email': 'ri-mail-line',
        'Channel::Api': 'ri-code-line',
        'Channel::Sms': 'ri-message-2-line',
      };
      return iconMap[this.channelType] || 'ri-chat-3-line';
    },
  },
};
</script>

<style scoped>
.channel-separator {
  display: flex;
  align-items: center;
  margin: 16px 0;
  padding: 0 16px;
}

.separator-line {
  flex: 1;
  height: 1px;
  background-color: #e2e8f0;
  opacity: 0.6;
}

.channel-badge {
  display: flex;
  align-items: center;
  background: #f8fafc;
  border: 1px solid #e2e8f0;
  border-radius: 16px;
  padding: 6px 12px;
  margin: 0 12px;
  font-size: 12px;
  font-weight: 500;
  color: #64748b;
}

.channel-icon {
  margin-right: 6px;
  display: flex;
  align-items: center;
}

.channel-icon i {
  font-size: 14px;
  color: #3b82f6;
}

.channel-name {
  text-transform: capitalize;
}

/* Dark mode support */
@media (prefers-color-scheme: dark) {
  .separator-line {
    background-color: #374151;
  }
  
  .channel-badge {
    background: #1f2937;
    border-color: #374151;
    color: #9ca3af;
  }
}
</style>
