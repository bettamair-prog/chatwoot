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

// Import separate endpoint dialogs
import VoiceToTextEndpointDialog from './VoiceToTextEndpointDialog.vue';
import TranslationEndpointDialog from './TranslationEndpointDialog.vue';

const store = useStore();
const showAlert = useAlert;
const dialogRef = ref(null);
const voiceToTextDialogRef = ref(null);
const translationDialogRef = ref(null);
const integrationLoaded = ref(false);
const isSubmitting = ref(false);

// Form data for API key
const apiKey = ref('');

// Error states
const apiKeyError = ref('');

const integration = computed(() => {
  return store.getters['integrations/getIntegration']('langflow') || {};
});

const uiFlags = computed(() => {
  return store.getters['integrations/getUIFlags'] || {};
});

// Check if we have any Langflow hooks
const hasLangflowHooks = computed(() => {
  return integration.value?.hooks && integration.value.hooks.length > 0;
});

// Check if API key is configured (basic connection)
const hasApiKey = computed(() => {
  return hasLangflowHooks.value && integration.value.hooks.some(hook => 
    hook.settings && hook.settings.api_key
  );
});

// Get API key from existing hooks
const existingApiKey = computed(() => {
  const apiKeyHook = integration.value.hooks?.find(hook => 
    hook.settings && hook.settings.api_key
  );
  return apiKeyHook?.settings?.api_key || '';
});

// Get endpoint hooks (hooks that have endpoint_url)
const endpointHooks = computed(() => {
  if (!integration.value?.hooks) return [];
  
  return integration.value.hooks.filter(hook => 
    hook.settings && hook.settings.endpoint_url
  );
});

// Get used endpoint types
const usedEndpointTypes = computed(() => {
  return endpointHooks.value.map(hook => hook.settings?.endpoint_type).filter(Boolean);
});

const integrationAction = computed(() => {
  if (hasLangflowHooks.value) {
    return 'disconnect';
  }
  return 'connect';
});

const resetForm = () => {
  apiKey.value = '';
  apiKeyError.value = '';
  isSubmitting.value = false;
};

const openLangflowDialog = () => {
  if (dialogRef.value) {
    dialogRef.value.open();
  }
};

// Methods for opening specific endpoint dialogs
const openVoiceToTextDialog = () => {
  if (usedEndpointTypes.value.includes('voice_to_text')) {
    showAlert('Voice-to-Text endpoint is already configured. Please edit the existing one.');
    return;
  }
  if (voiceToTextDialogRef.value) {
    voiceToTextDialogRef.value.openDialog();
  }
};

const openTranslationDialog = () => {
  const availableTranslationTypes = ['translate_russian_to_spanish', 'translate_spanish_to_russian']
    .filter(type => !usedEndpointTypes.value.includes(type));
  
  if (availableTranslationTypes.length === 0) {
    showAlert('All translation endpoint types are already configured. Please edit existing endpoints.');
    return;
  }
  
  if (translationDialogRef.value) {
    translationDialogRef.value.openDialog();
  }
};

// Method to edit endpoints
const editEndpoint = (hook) => {
  const endpointType = hook.settings?.endpoint_type;
  
  if (endpointType === 'voice_to_text') {
    if (voiceToTextDialogRef.value) {
      voiceToTextDialogRef.value.editEndpoint(hook);
    }
  } else if (endpointType === 'translate_russian_to_spanish' || endpointType === 'translate_spanish_to_russian') {
    if (translationDialogRef.value) {
      translationDialogRef.value.editEndpoint(hook);
    }
  }
};

// Handle success from endpoint dialogs
const handleEndpointSuccess = () => {
  // Reload integration data to reflect changes
  initializeLangflowIntegration();
};

const validateForm = () => {
  if (!apiKey.value.trim()) {
    apiKeyError.value = 'API Key is required';
    return false;
  } else {
    apiKeyError.value = '';
    return true;
  }
};

const handleLangflowSubmit = async () => {
  try {
    if (!validateForm()) {
      return;
    }

    isSubmitting.value = true;
    
    const hookData = {
      app_id: 'langflow',
      status: 'enabled',
      settings: {
        api_key: apiKey.value,
        enabled: true
      }
    };

    await integrationAPI.createHook(hookData);
    
    showAlert('Langflow API key connected successfully!');
    
    // Refresh integrations
    await store.dispatch('integrations/get');
    
    // Close dialog
    if (dialogRef.value) {
      dialogRef.value.close();
    }
    
    resetForm();
  } catch (error) {
    showAlert('Failed to connect Langflow API key. Please check your key and try again.');
    console.error('Langflow integration error:', error);
  } finally {
    isSubmitting.value = false;
  }
};

const initializeLangflowIntegration = async () => {
  await store.dispatch('integrations/get');
  integrationLoaded.value = true;
};

const deleteEndpoint = async (hookId) => {
  try {
    await integrationAPI.deleteHook(hookId);
    showAlert('Endpoint deleted successfully!');
    
    // Refresh integrations
    await store.dispatch('integrations/get');
  } catch (error) {
    showAlert('Failed to delete endpoint. Please try again.');
    console.error('Delete endpoint error:', error);
  }
};

onMounted(() => {
  initializeLangflowIntegration();
});
</script>

<template>
  <div class="flex-grow flex-shrink p-4 overflow-auto max-w-6xl mx-auto">
    <div v-if="integrationLoaded && !uiFlags.isCreatingLangflow">
      <Integration
        integration-id="langflow"
        integration-name="Langflow"
        integration-description="Integrate with Langflow to leverage AI-powered translation services and custom text processing workflows. Configure different flows for translation, voice-to-text, and other AI-powered text processing tasks."
        :integration-enabled="hasLangflowHooks"
        :integration-action="integrationAction"
        :delete-confirmation-text="{
          title: $t('INTEGRATION_SETTINGS.LANGFLOW.DELETE.TITLE'),
          message: $t('INTEGRATION_SETTINGS.LANGFLOW.DELETE.MESSAGE'),
        }"
      >
        <template #action>
          <div v-if="!hasApiKey" class="flex gap-2">
            <Button
              faded
              blue
              :label="$t('INTEGRATION_SETTINGS.CONNECT.BUTTON_TEXT')"
              @click="openLangflowDialog"
            />
          </div>
        </template>
      </Integration>
      
      <!-- Endpoints List -->
      <div v-if="hasApiKey && endpointHooks.length > 0" class="mt-6">
        <div class="outline outline-n-container outline-1 bg-n-alpha-3 rounded-md shadow p-6">
          <div class="mb-4 flex justify-between items-center">
            <h3 class="text-lg font-medium text-n-slate-12">Configured Endpoints</h3>
            <!-- Add Endpoint Buttons for different types -->
            <div class="flex gap-2">
              <Button
                v-if="!usedEndpointTypes.includes('voice_to_text')"
                faded
                blue
                label="Add Voice-to-Text"
                icon="plus"
                @click="openVoiceToTextDialog"
              />
              <Button
                v-if="!usedEndpointTypes.includes('translate_russian_to_spanish') || !usedEndpointTypes.includes('translate_spanish_to_russian')"
                faded
                green
                label="Add Translation"
                icon="plus"
                @click="openTranslationDialog"
              />
            </div>
          </div>
          <div class="w-full">
            <table>
              <thead class="[&>th]:font-semibold [&>th]:tracking-[1px] ltr:[&>th]:text-left rtl:[&>th]:text-right [&>th]:px-2.5 [&>th]:uppercase [&>th]:text-n-slate-12">
                <th class="ltr:!pl-0 rtl:!pr-0">Name</th>
                <th>Type</th>
                <th>URL</th>
                <th></th>
              </thead>
              <tbody>
                <tr
                  v-for="hook in endpointHooks"
                  :key="hook.id"
                  class="[&>td]:p-2.5 [&>td]:text-n-slate-12 [&>td]:text-sm"
                >
                  <td class="ltr:!pl-0 rtl:!pr-0 font-medium">
                    {{ hook.settings.endpoint_name || 'Unnamed Endpoint' }}
                  </td>
                  <td class="font-normal">
                    {{ hook.settings.endpoint_type || 'translate_russian_to_spanish' }}
                  </td>
                  <td class="max-w-xs truncate font-normal">
                    {{ hook.settings.endpoint_url }}
                  </td>
                  <td class="flex justify-end gap-1">
                    <Button
                      v-tooltip.top="Edit"
                      icon="i-lucide-pencil"
                      xs
                      slate
                      faded
                      @click="editEndpoint(hook)"
                    />
                    <Button
                      v-tooltip.top="Delete"
                      icon="i-lucide-trash-2"
                      xs
                      ruby
                      faded
                      @click="deleteEndpoint(hook.id)"
                    />
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>
      </div>
      
      <!-- Show Add Endpoint button when API key exists but no endpoints configured -->
      <div v-else-if="hasApiKey && endpointHooks.length === 0" class="mt-6 text-center">
        <div class="outline outline-n-container outline-1 bg-n-alpha-3 rounded-md shadow p-8">
          <h3 class="text-lg font-medium text-n-slate-12 mb-4">No Endpoints Configured</h3>
          <p class="text-n-slate-11 mb-6">Add your first Langflow endpoint to start using AI-powered services.</p>
          <div class="flex gap-4 justify-center">
            <Button
              faded
              blue
              label="Add Voice-to-Text"
              icon="plus"
              @click="openVoiceToTextDialog"
            />
            <Button
              faded
              green
              label="Add Translation"
              icon="plus"
              @click="openTranslationDialog"
            />
          </div>
        </div>
      </div>
      
      <!-- API Key Dialog -->
      <Dialog
        ref="dialogRef"
        title="Connect Langflow API"
        :is-loading="isSubmitting"
        @confirm="handleLangflowSubmit"
        @close="resetForm"
      >
        <div class="space-y-4">
          <Input
            v-model="apiKey"
            label="API Key"
            placeholder="Enter your Langflow API key"
            type="password"
            :message="apiKeyError || 'Your Langflow API key for authentication'"
            :message-type="apiKeyError ? 'error' : 'info'"
          />
        </div>
      </Dialog>
      
      <!-- Separate Endpoint Dialogs -->
      <VoiceToTextEndpointDialog
        ref="voiceToTextDialogRef"
        :api-key="existingApiKey"
        @success="handleEndpointSuccess"
      />
      
      <TranslationEndpointDialog
        ref="translationDialogRef"
        :api-key="existingApiKey"
        :used-endpoint-types="usedEndpointTypes"
        @success="handleEndpointSuccess"
      />
    </div>
    
    <div v-else class="flex items-center justify-center flex-1">
      <Spinner size="" color-scheme="primary" />
    </div>
  </div>
</template>