<script setup>
import { ref, computed, onMounted } from 'vue';
import { useStore } from 'vuex';
import { useAlert } from 'dashboard/composables';
import Integration from './Integration.vue';
import Spinner from 'shared/components/Spinner.vue';
import integrationAPI from 'dashboard/api/integrations';

import Input from 'dashboard/components-next/input/Input.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Button from 'dashboard/components-next/button/Button.vue';

const store = useStore();
const showAlert = useAlert();
const integrationLoaded = ref(false);
const isSubmitting = ref(false);

// Prompt content for each flow
const aiDirectPrompt = ref('');
const replyPrompt = ref('');
const summaryPrompt = ref('');

// Error states
const aiDirectError = ref('');
const replyError = ref('');
const summaryError = ref('');

const integration = computed(() => {
  return store.getters['integrations/getIntegration']('openai') || {};
});

const uiFlags = computed(() => {
  return store.getters['integrations/getUIFlags'] || {};
});

// Check if we have any OpenAI hooks
const hasOpenAIHooks = computed(() => {
  return integration.value?.hooks && integration.value.hooks.length > 0;
});

// Check if API key is configured
const hasApiKey = computed(() => {
  return hasOpenAIHooks.value && integration.value.hooks.some(hook =>
    hook.app_id === 'openai'
  );
});

const integrationAction = computed(() => {
  if (hasOpenAIHooks.value) {
    return 'disconnect';
  }
  return 'connect';
});

const resetForm = () => {
  aiDirectPrompt.value = '';
  replyPrompt.value = '';
  summaryPrompt.value = '';
  aiDirectError.value = '';
  replyError.value = '';
  summaryError.value = '';
  isSubmitting.value = false;
};

// Load existing prompts from hooks
const loadExistingPrompts = () => {
  if (!integration.value?.hooks) return;

  // Find the OpenAI hook specifically
  const openaiHook = integration.value.hooks.find(hook =>
    hook.app_id === 'openai'
  );

  if (openaiHook?.settings?.prompts) {
    const prompts = openaiHook.settings.prompts;
    aiDirectPrompt.value = prompts.ai_direct || '';
    replyPrompt.value = prompts.reply || '';
    summaryPrompt.value = prompts.summary || '';
  } else {
    // Load from default prompt files if no custom prompts exist
    loadDefaultPrompts();
  }
};

// Load default prompts from files
const loadDefaultPrompts = async () => {
  try {
    const response = await integrationAPI.getOpenAIPrompts();
    const defaultPrompts = response.data.prompts;
    
    aiDirectPrompt.value = defaultPrompts.ai_direct || '';
    replyPrompt.value = defaultPrompts.reply || '';
    summaryPrompt.value = defaultPrompts.summary || '';
  } catch (error) {
    console.error('Error loading default prompts:', error);
    // Fallback to empty strings if API fails
    aiDirectPrompt.value = '';
    replyPrompt.value = '';
    summaryPrompt.value = '';
  }
};

const validatePrompts = () => {
  let isValid = true;

  if (!aiDirectPrompt.value.trim()) {
    aiDirectError.value = 'AI Direct prompt is required';
    isValid = false;
  } else {
    aiDirectError.value = '';
  }

  if (!replyPrompt.value.trim()) {
    replyError.value = 'Reply prompt is required';
    isValid = false;
  } else {
    replyError.value = '';
  }

  if (!summaryPrompt.value.trim()) {
    summaryError.value = 'Summary prompt is required';
    isValid = false;
  } else {
    summaryError.value = '';
  }

  return isValid;
};

const handlePromptsSubmit = async () => {
  try {
    if (!validatePrompts()) {
      return;
    }

    isSubmitting.value = true;

    // Find existing OpenAI hook
    const existingHook = integration.value.hooks?.find(hook =>
      hook.app_id === 'openai'
    );

    if (existingHook) {
      // Update existing hook with prompts
      const updatedSettings = {
        ...existingHook.settings,
        prompts: {
          ai_direct: aiDirectPrompt.value,
          reply: replyPrompt.value,
          summary: summaryPrompt.value
        }
      };

      const hookData = {
        app_id: 'openai',
        status: 'enabled',
        settings: updatedSettings
      };

      await integrationAPI.updateHook(existingHook.id, hookData);
      showAlert('OpenAI prompts updated successfully!');
    } else {
      // Create new hook if none exists
      const hookData = {
        app_id: 'openai',
        status: 'enabled',
        settings: {
          prompts: {
            ai_direct: aiDirectPrompt.value,
            reply: replyPrompt.value,
            summary: summaryPrompt.value
          }
        }
      };

      await integrationAPI.createHook(hookData);
      showAlert('OpenAI prompts configured successfully!');
    }

    // Refresh integrations
    await store.dispatch('integrations/get');

  } catch (error) {
    showAlert('Failed to save OpenAI prompts. Please try again.');
    console.error('OpenAI prompts error:', error);
  } finally {
    isSubmitting.value = false;
  }
};

const initializeOpenAIIntegration = async () => {
  await store.dispatch('integrations/get');
  loadExistingPrompts();
  integrationLoaded.value = true;
};

onMounted(() => {
  initializeOpenAIIntegration();
});
</script>

<template>
  <div class="flex-grow flex-shrink p-4 overflow-auto max-w-6xl mx-auto">
    <div v-if="integrationLoaded && !uiFlags.isCreatingOpenAI">
      <Integration
        integration-id="openai"
        integration-name="OpenAI"
        integration-description="Configure OpenAI integration for AI-powered conversation assistance. Customize prompts for different AI flows to match your business needs."
        :integration-enabled="hasOpenAIHooks"
        :integration-action="integrationAction"
        :delete-confirmation-text="{
          title: $t('INTEGRATION_SETTINGS.OPENAI.DELETE.TITLE'),
          message: $t('INTEGRATION_SETTINGS.OPENAI.DELETE.MESSAGE'),
        }"
      />

      <!-- Prompts Configuration Section -->
      <div v-if="hasApiKey" class="mt-6">
        <div class="outline outline-n-container outline-1 bg-n-alpha-3 rounded-md shadow p-6">
          <div class="mb-6">
            <h3 class="text-lg font-medium text-n-slate-12 mb-2">AI Flow Prompts</h3>
            <p class="text-n-slate-11 text-sm">Customize the prompts used for different AI assistance flows. Each prompt defines how the AI responds in specific scenarios.</p>
          </div>

          <!-- AI Direct Prompt -->
          <div class="mb-6">
            <label class="block text-sm font-medium text-n-slate-12 mb-2">
              AI Direct
            </label>
            <p class="text-n-slate-11 text-xs mb-3">Direct AI response generation for conversations</p>
            <textarea
              v-model="aiDirectPrompt"
              class="w-full h-96 p-3 border border-n-weak rounded-md bg-n-alpha-1 text-n-slate-12 text-sm font-mono resize-none focus:outline-none focus:ring-2 focus:ring-n-blue-9 focus:border-n-blue-9"
              :class="{ 'border-n-ruby-9': aiDirectError }"
              placeholder="Enter the AI Direct prompt..."
            ></textarea>
            <p v-if="aiDirectError" class="text-n-ruby-11 text-xs mt-1">{{ aiDirectError }}</p>
          </div>

          <!-- Reply Prompt -->
          <div class="mb-6">
            <label class="block text-sm font-medium text-n-slate-12 mb-2">
              Reply Suggestion
            </label>
            <p class="text-n-slate-11 text-xs mb-3">AI-generated reply suggestions for agents</p>
            <textarea
              v-model="replyPrompt"
              class="w-full h-96 p-3 border border-n-weak rounded-md bg-n-alpha-1 text-n-slate-12 text-sm font-mono resize-none focus:outline-none focus:ring-2 focus:ring-n-blue-9 focus:border-n-blue-9"
              :class="{ 'border-n-ruby-9': replyError }"
              placeholder="Enter the Reply Suggestion prompt..."
            ></textarea>
            <p v-if="replyError" class="text-n-ruby-11 text-xs mt-1">{{ replyError }}</p>
          </div>

          <!-- Summary Prompt -->
          <div class="mb-6">
            <label class="block text-sm font-medium text-n-slate-12 mb-2">
              Summary
            </label>
            <p class="text-n-slate-11 text-xs mb-3">AI-generated conversation summaries</p>
            <textarea
              v-model="summaryPrompt"
              class="w-full h-96 p-3 border border-n-weak rounded-md bg-n-alpha-1 text-n-slate-12 text-sm font-mono resize-none focus:outline-none focus:ring-2 focus:ring-n-blue-9 focus:border-n-blue-9"
              :class="{ 'border-n-ruby-9': summaryError }"
              placeholder="Enter the Summary prompt..."
            ></textarea>
            <p v-if="summaryError" class="text-n-ruby-11 text-xs mt-1">{{ summaryError }}</p>
          </div>

          <!-- Save Button -->
          <div class="flex justify-end">
            <Button
              :label="isSubmitting ? 'Saving...' : 'Save Prompts'"
              :disabled="isSubmitting"
              blue
              @click="handlePromptsSubmit"
            />
          </div>
        </div>
      </div>

      <!-- No API Key Message -->
      <div v-else class="mt-6 text-center">
        <div class="outline outline-n-container outline-1 bg-n-alpha-3 rounded-md shadow p-8">
          <h3 class="text-lg font-medium text-n-slate-12 mb-4">OpenAI Integration Required</h3>
          <p class="text-n-slate-11 mb-6">Configure your OpenAI API key first to customize AI prompts.</p>
          <Button
            faded
            blue
            :label="$t('INTEGRATION_SETTINGS.CONNECT.BUTTON_TEXT')"
            @click="$router.push({ name: 'settings_integrations' })"
          />
        </div>
      </div>
    </div>

    <div v-else class="flex items-center justify-center flex-1">
      <Spinner size="" color-scheme="primary" />
    </div>
  </div>
</template>
