<template>
  <div class="channel-separator">
    <div class="separator-line"></div>
    <div class="channel-badge">
      <div class="channel-icon">
        <img 
          v-if="customIconUrl" 
          :src="customIconUrl" 
          :alt="channelName"
          class="custom-icon"
        />
        <i v-else :class="channelIconClass"></i>
      </div>
      <span class="channel-name">{{ channelName }}</span>
    </div>
    <div class="separator-line"></div>
  </div>
</template>

<script>
// Импортируем иконки для предзагрузки
import whatsappIcon from 'dashboard/assets/images/inboxes/whatsapp.webp';
import wallapopIcon from 'dashboard/assets/images/inboxes/wallapop.webp';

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
    apiMedium: {
      type: String,
      default: '',
    },
  },
  data() {
    return {
      // Предзагруженные иконки
      preloadedIcons: {
        whatsapp: whatsappIcon,
        wallapop: wallapopIcon,
      },
    };
  },
  computed: {
    customIconUrl() {
      // Используем предзагруженные иконки
      if (this.channelType === 'Channel::Api' && this.apiMedium) {
        return this.preloadedIcons[this.apiMedium] || null;
      }
      return null;
    },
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

.channel-icon .custom-icon {
  width: 14px;
  height: 14px;
  object-fit: contain;
}

.icon-placeholder {
  width: 14px;
  height: 14px;
  background: linear-gradient(90deg, #f1f5f9 25%, #e2e8f0 50%, #f1f5f9 75%);
  background-size: 200% 100%;
  animation: shimmer 1.5s infinite;
  border-radius: 2px;
}

@keyframes shimmer {
  0% {
    background-position: -200% 0;
  }
  100% {
    background-position: 200% 0;
  }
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
