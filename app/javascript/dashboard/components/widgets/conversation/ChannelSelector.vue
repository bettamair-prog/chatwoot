<template>
  <div class="relative">
    <!-- Button showing current channel -->
    <NextButton
      slate
      faded
      sm
      @click="toggleDropdown"
    >
      <span class="flex items-center gap-1">
        <img
          v-if="currentInbox && iconSrcForInbox(currentInbox)"
          :src="iconSrcForInbox(currentInbox)"
          :alt="currentInbox.name"
          class="w-4 h-4 object-contain"
          draggable="false"
        />
        <span class="text-xs">{{ currentInbox ? currentInbox.name : 'Select' }}</span>
        <i class="ri-arrow-down-s-line text-xs"></i>
      </span>
    </NextButton>
    
    <!-- Dropdown menu -->
    <div
      v-if="showDropdown"
      class="absolute bottom-full right-0 mb-2 bg-white dark:bg-n-slate-1 border border-n-weak rounded-lg shadow-lg z-50 min-w-48"
    >
      <div class="py-1">
        <!-- Visible inboxes: all non-WhatsApp + WhatsApp (used + optionally more) -->
        <button
          v-for="inbox in visibleInboxes"
          :key="inbox.id"
          class="w-full px-3 py-2 text-left hover:bg-n-slate-2 dark:hover:bg-n-slate-3 transition-colors duration-150 flex items-center gap-2 text-sm"
          :class="{
            'bg-n-slate-2 dark:bg-n-slate-3': activeInboxId === inbox.id
          }"
          @click.stop="selectInbox(inbox)"
        >
          <img
            v-if="iconSrcForInbox(inbox)"
            :src="iconSrcForInbox(inbox)"
            :alt="inbox.name"
            class="w-4 h-4 object-contain"
            draggable="false"
          />
          <i v-else class="ri-chat-3-line text-sm"></i>
          <span class="flex-1">{{ inbox.name }}</span>
          <span v-if="activeInboxId === inbox.id" class="text-green-600">
            <i class="ri-check-line text-sm"></i>
          </span>
          
        </button>

        <!-- One-way expand button for hidden WhatsApp inboxes -->
        <div
          v-if="showLoadMoreWhatsappsButton && !showMoreWhatsapps"
          class="h-9 px-0 flex items-center justify-center"
        >
          <button
            type="button"
            @click.stop="expandWhatsapps"
            class="h-5 my-2 mx-4 px-1 text-[13px] underline text-n-blue-11 hover:text-n-blue-12 bg-transparent border-0 outline-none ring-0 focus:outline-none focus:ring-0 focus-visible:outline-none focus-visible:ring-0 active:outline-none"
            style="outline: none; box-shadow: none; -webkit-tap-highlight-color: transparent;"
          >
            Show options
          </button>
        </div>

        <!-- Hidden WhatsApp inboxes when expanded -->
        <button
          v-for="inbox in hiddenWhatsapps"
          v-show="showMoreWhatsapps"
          :key="`hidden-${inbox.id}`"
          class="w-full px-3 py-2 text-left hover:bg-n-slate-2 dark:hover:bg-n-slate-3 transition-colors duration-150 flex items-center gap-2 text-sm"
          :class="{
            'bg-n-slate-2 dark:bg-n-slate-3': activeInboxId === inbox.id
          }"
          @click.stop="selectInbox(inbox)"
        >
          <img
            v-if="iconSrcForInbox(inbox)"
            :src="iconSrcForInbox(inbox)"
            :alt="inbox.name"
            class="w-4 h-4 object-contain"
            draggable="false"
          />
          <i v-else class="ri-chat-3-line text-sm"></i>
          <span class="flex-1">{{ inbox.name }}</span>
          <span v-if="activeInboxId === inbox.id" class="text-green-600">
            <i class="ri-check-line text-sm"></i>
          </span>
          
        </button>
      </div>
    </div>
    
    <!-- Backdrop to close dropdown -->
    <div
      v-if="showDropdown"
      class="fixed inset-0 z-40"
      @click.stop="showDropdown = false"
    ></div>
  </div>
</template>

<script>
import NextButton from 'dashboard/components-next/button/Button.vue';
import whatsappIcon from 'dashboard/assets/images/inboxes/whatsapp.webp';
import wallapopIcon from 'dashboard/assets/images/inboxes/wallapop.webp';

export default {
  name: 'ChannelSelector',
  components: {
    NextButton,
  },
  props: {
    availableInboxes: {
      type: Array,
      default: () => [],
    },
    currentInboxId: {
      type: [Number, String],
      default: null,
    },
    preferredInboxId: {
      type: [Number, String],
      default: null,
    },
  },
  emits: ['channel-changed'],
  data() {
    return {
      showDropdown: false,
      // Local selection to reflect change instantly
      localSelectedInboxId: null,
      // Controls expansion of hidden WhatsApp inboxes
      showMoreWhatsapps: false,
    };
  },
  computed: {
    activeInboxId() {
      // For highlighting: local selection, then preferred, then current to reflect initial chosen state
      return this.localSelectedInboxId || this.preferredInboxId || this.currentInboxId;
    },
    currentInbox() {
  // Prefer local selection, then preferred, then current inbox
  const inboxId = this.localSelectedInboxId || this.preferredInboxId || this.currentInboxId;
      const result = this.availableInboxes.find(inbox => inbox.id === inboxId);
      console.log('🎯 ChannelSelector currentInbox computed:', {
        localSelectedInboxId: this.localSelectedInboxId,
        preferredInboxId: this.preferredInboxId,
        currentInboxId: this.currentInboxId,
        inboxId,
        result: result ? result.name : 'null'
      });
      return result;
    },
    selectedChat() {
      // current selected conversation from store
      try {
        return this.$store.getters.getSelectedChat || {};
      } catch (_) {
        return {};
      }
    },
    isWhatsAppInbox() {
      return inbox =>
        inbox?.channel_type === 'Channel::Api' &&
        (inbox?.additional_attributes?.api_medium || '') === 'whatsapp';
    },
    whatsappInboxes() {
      return (this.availableInboxes || []).filter(ix => this.isWhatsAppInbox(ix));
    },
    nonWhatsAppInboxes() {
      return (this.availableInboxes || []).filter(ix => !this.isWhatsAppInbox(ix));
    },
    usedWhatsAppIds() {
      const used = new Set();
      const msgs = this.selectedChat?.messages || [];
      // Build a quick lookup for WhatsApp inbox IDs
      const whatsappIds = new Set(this.whatsappInboxes.map(ix => ix.id));
      msgs.forEach(m => {
        const mid = m?.inbox_id || m?.inboxId || m?.inbox?.id;
        if (mid && whatsappIds.has(Number(mid))) used.add(Number(mid));
      });
      // Include immediate selection/current if it's a WhatsApp inbox
      const candidateIds = [this.localSelectedInboxId, this.preferredInboxId, this.currentInboxId]
        .filter(Boolean)
        .map(Number);
      candidateIds.forEach(id => {
        if (whatsappIds.has(id)) used.add(id);
      });
      return used;
    },
    usedWhatsapps() {
      const used = this.usedWhatsAppIds;
      return this.whatsappInboxes.filter(ix => used.has(Number(ix.id)));
    },
    hiddenWhatsapps() {
      // WhatsApp inboxes not yet used with this contact
      const used = this.usedWhatsAppIds;
      return this.whatsappInboxes.filter(ix => !used.has(Number(ix.id)));
    },
    visibleWhatsapps() {
      // If none used yet, show all to allow the first selection
      if (!this.usedWhatsapps.length) return this.whatsappInboxes;
      // Otherwise show only used, plus optionally expanded hidden
      return this.usedWhatsapps;
    },
    showLoadMoreWhatsappsButton() {
      // Show one-way expand button only when some WhatsApps are used and there are more hidden
      return this.usedWhatsapps.length > 0 && this.hiddenWhatsapps.length > 0;
    },
    visibleInboxes() {
      // Combine non-WhatsApp inboxes with current visible WhatsApps
      return [...this.nonWhatsAppInboxes, ...this.visibleWhatsapps];
    },
  },
  methods: {
    iconSrcForInbox(inbox) {
      try {
        if (inbox?.channel_type !== 'Channel::Api') return null;
        const medium = inbox?.additional_attributes?.api_medium || '';
  if (medium === 'whatsapp') return whatsappIcon;
  if (medium === 'wallapop') return wallapopIcon;
        return null;
      } catch (_) {
        return null;
      }
    },
    expandWhatsapps() {
      // One-way expansion: reveal hidden WhatsApps and hide the button
      this.showMoreWhatsapps = true;
    },
    toggleDropdown() {
      console.log('🔘 ChannelSelector: toggleDropdown called');
      console.log('🔘 Current showDropdown:', this.showDropdown);
      console.log('🔘 Available inboxes:', this.availableInboxes);
      const next = !this.showDropdown;
      this.showDropdown = next;
      if (next) {
        // Reset one-way expansion every time dropdown opens
        this.showMoreWhatsapps = false;
      }
      console.log('🔘 New showDropdown:', this.showDropdown);
    },
    selectInbox(inbox) {
      console.log('🎯 ChannelSelector: selectInbox called with:', inbox);
  // Update local selection immediately for instant UI feedback
  this.localSelectedInboxId = inbox.id;
  this.showDropdown = false;
      this.$emit('channel-changed', inbox);
      console.log('✅ ChannelSelector: channel-changed event emitted');
    },
  },
};
</script>
