<template>
  <Dialog 
    ref="dialogRef"
    :title="isEditing ? 'Edit Translation Endpoint' : 'Add Translation Endpoint'"
    :is-loading="isSubmitting"
    @confirm="handleSubmit"
    @close="closeDialog"
  >
    <div class="space-y-4">
      <!-- Endpoint Type -->
      <div>
        <label class="block text-sm font-medium text-gray-700 mb-1">
          Endpoint Type
        </label>
        <select
          v-model="endpointType"
          class="w-full rounded-md border-gray-300 shadow-sm focus:border-indigo-500 focus:ring-indigo-500"
          :disabled="isEditing"
        >
              <option 
                v-for="option in availableEndpointTypes" 
                :key="option.value" 
                :value="option.value"
              >
                {{ option.label }}
              </option>
            </select>
          </div>

          <!-- Endpoint Name -->
          <Input
            v-model="endpointName"
            label="Endpoint Name"
            placeholder="Translate RU to ES"
            :message="endpointNameError"
            :message-type="endpointNameError ? 'error' : ''"
          />

          <!-- Endpoint URL -->
          <Input
            v-model="endpointUrl"
            label="Endpoint URL"
            placeholder="http://langflow-langflow-1:7860/api/v1/run/RU-ES"
            :message="endpointUrlError || 'The URL to your Langflow translation endpoint'"
            :message-type="endpointUrlError ? 'error' : 'info'"
          />

          <!-- Auto-translate settings - only for Spanish→Russian -->
          <div v-if="isSpanishToRussian" class="space-y-4 p-4 bg-gray-50 rounded-lg">
            <h4 class="text-sm font-medium text-gray-700">Auto-Translation Settings</h4>
            <p class="text-xs text-gray-500">These settings apply only to Spanish → Russian translation</p>
            
            <label class="flex items-center space-x-2">
              <input
                v-model="autoTranslateEnabled"
                type="checkbox"
                class="rounded border-gray-300 text-indigo-600 focus:ring-indigo-500"
              />
              <span class="text-sm text-gray-700">Enable automatic translation for new messages</span>
            </label>
            
            <div v-if="autoTranslateEnabled" class="space-y-3">
              <div>
                <label class="block text-sm font-medium text-gray-700 mb-1">
                  Target Language
                </label>
                <select
                  v-model="autoTranslateDefaultLanguage"
                  class="w-full rounded-md border-gray-300 shadow-sm focus:border-indigo-500 focus:ring-indigo-500"
                >
                  <option value="ru">Russian (ru)</option>
                  <option value="es">Spanish (es)</option>
                  <option value="en">English (en)</option>
                  <option value="fr">French (fr)</option>
                  <option value="de">German (de)</option>
                </select>
              </div>
              
              <div>
                <label class="block text-sm font-medium text-gray-700 mb-1">
                  Max Concurrent Requests
                </label>
                <input
                  v-model.number="autoTranslateMaxConcurrentRequests"
                  type="number"
                  min="1"
                  max="10"
                  class="w-full rounded-md border-gray-300 shadow-sm focus:border-indigo-500 focus:ring-indigo-500"
                />
                <p class="text-xs text-gray-500 mt-1">
                  Maximum number of translation requests to process simultaneously (1-10)
                </p>
              </div>
            </div>
          </div>
    </div>
  </Dialog>
</template>

<script setup>
import { ref, computed } from 'vue';
import { useAlert } from 'dashboard/composables';
import integrationAPI from 'dashboard/api/integrations';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Button from 'dashboard/components-next/button/Button.vue';

const props = defineProps({
  apiKey: {
    type: String,
    required: true
  },
  usedEndpointTypes: {
    type: Array,
    default: () => []
  }
});

const emit = defineEmits(['success', 'close']);

const showAlert = useAlert;
const dialogRef = ref(null);
const isSubmitting = ref(false);

// Form data
const endpointType = ref('translate_russian_to_spanish');
const endpointName = ref('');
const endpointUrl = ref('');
const editingHook = ref(null);

// Auto-translate settings
const autoTranslateEnabled = ref(false);
const autoTranslateDefaultLanguage = ref('ru');
const autoTranslateMaxConcurrentRequests = ref(1);

// Error states
const endpointNameError = ref('');
const endpointUrlError = ref('');

const endpointTypeOptions = [
  { label: 'Translate Russian → Spanish', value: 'translate_russian_to_spanish' },
  { label: 'Translate Spanish → Russian', value: 'translate_spanish_to_russian' },
];

const isEditing = computed(() => !!editingHook.value);

const isSpanishToRussian = computed(() => {
  return endpointType.value === 'translate_spanish_to_russian';
});

const availableEndpointTypes = computed(() => {
  if (isEditing.value) {
    // When editing, allow current type plus unused types
    const currentEditingType = editingHook.value?.settings?.endpoint_type;
    return endpointTypeOptions.filter(option => {
      return option.value === currentEditingType || !props.usedEndpointTypes.includes(option.value);
    });
  } else {
    // When creating new, only show unused types
    return endpointTypeOptions.filter(option => {
      return !props.usedEndpointTypes.includes(option.value);
    });
  }
});

const validateForm = () => {
  let isValid = true;
  
  if (!endpointName.value.trim()) {
    endpointNameError.value = 'Endpoint name is required';
    isValid = false;
  } else {
    endpointNameError.value = '';
  }
  
  if (!endpointUrl.value.trim()) {
    endpointUrlError.value = 'Endpoint URL is required';
    isValid = false;
  } else if (!endpointUrl.value.startsWith('http')) {
    endpointUrlError.value = 'Please enter a valid URL (starting with http:// or https://)';
    isValid = false;
  } else {
    endpointUrlError.value = '';
  }
  
  return isValid;
};

const resetForm = () => {
  endpointType.value = availableEndpointTypes.value.length > 0 
    ? availableEndpointTypes.value[0].value 
    : 'translate_russian_to_spanish';
  endpointName.value = '';
  endpointUrl.value = '';
  autoTranslateEnabled.value = false;
  autoTranslateDefaultLanguage.value = 'ru';
  autoTranslateMaxConcurrentRequests.value = 1;
  endpointNameError.value = '';
  endpointUrlError.value = '';
  editingHook.value = null;
  isSubmitting.value = false;
};

const handleSubmit = async () => {
  if (!validateForm()) {
    return;
  }

  isSubmitting.value = true;

  try {
    const hookData = {
      app_id: 'langflow',
      status: 'enabled',
      settings: {
        api_key: props.apiKey,
        endpoint_name: endpointName.value,
        endpoint_url: endpointUrl.value,
        endpoint_type: endpointType.value,
        enabled: true
      }
    };

    // Add auto-translate settings only for Spanish→Russian
    if (isSpanishToRussian.value) {
      hookData.settings.auto_translate_enabled = autoTranslateEnabled.value;
      hookData.settings.auto_translate_default_language = autoTranslateDefaultLanguage.value;
      hookData.settings.auto_translate_max_concurrent_requests = autoTranslateMaxConcurrentRequests.value;
    }

    if (isEditing.value) {
      // Update existing endpoint
      hookData.settings = {
        ...editingHook.value.settings,
        endpoint_name: endpointName.value,
        endpoint_url: endpointUrl.value,
        endpoint_type: endpointType.value,
        enabled: true
      };

      // Add auto-translate settings only for Spanish→Russian
      if (isSpanishToRussian.value) {
        hookData.settings.auto_translate_enabled = autoTranslateEnabled.value;
        hookData.settings.auto_translate_default_language = autoTranslateDefaultLanguage.value;
        hookData.settings.auto_translate_max_concurrent_requests = autoTranslateMaxConcurrentRequests.value;
      }
      
      await integrationAPI.updateHook(editingHook.value.id, hookData);
      showAlert(`${endpointName.value} endpoint updated successfully!`);
    } else {
      // Create new endpoint
      await integrationAPI.createHook(hookData);
      showAlert(`${endpointName.value} endpoint added successfully!`);
    }

    emit('success');
    closeDialog();
  } catch (error) {
    console.error('Translation endpoint error:', error);
    showAlert('Failed to save endpoint. Please check your settings and try again.');
  } finally {
    isSubmitting.value = false;
  }
};

const openDialog = () => {
  if (dialogRef.value) {
    dialogRef.value.open();
  }
};

const closeDialog = () => {
  resetForm();
  if (dialogRef.value) {
    dialogRef.value.close();
  }
  emit('close');
};

const editEndpoint = (hook) => {
  editingHook.value = hook;
  endpointType.value = hook.settings.endpoint_type || 'translate_russian_to_spanish';
  endpointName.value = hook.settings.endpoint_name || '';
  endpointUrl.value = hook.settings.endpoint_url || '';
  
  // Load auto-translate settings
  autoTranslateEnabled.value = hook.settings.auto_translate_enabled || false;
  autoTranslateDefaultLanguage.value = hook.settings.auto_translate_default_language || 'ru';
  autoTranslateMaxConcurrentRequests.value = hook.settings.auto_translate_max_concurrent_requests || 1;
  
  // Clear errors
  endpointNameError.value = '';
  endpointUrlError.value = '';
  
  openDialog();
};

// Expose methods to parent
defineExpose({
  openDialog,
  editEndpoint
});
</script>
