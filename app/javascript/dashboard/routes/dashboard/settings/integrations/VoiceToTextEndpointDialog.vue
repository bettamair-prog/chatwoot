<template>
  <Dialog 
    ref="dialogRef"
    :title="isEditing ? 'Edit Voice-to-Text Endpoint' : 'Add Voice-to-Text Endpoint'"
    :is-loading="isSubmitting"
    @confirm="handleSubmit"
    @close="closeDialog"
  >
    <div class="space-y-4">
      <!-- Endpoint Name -->
      <Input
        v-model="endpointName"
        label="Endpoint Name"
        placeholder="Voice to Text"
        :message="endpointNameError"
        :message-type="endpointNameError ? 'error' : ''"
      />

      <!-- Endpoint URL -->
      <Input
        v-model="endpointUrl"
        label="Endpoint URL"
        placeholder="http://langflow-langflow-1:7860/api/v1/run/voice-to-text"
        :message="endpointUrlError || 'The URL to your Langflow voice-to-text endpoint'"
        :message-type="endpointUrlError ? 'error' : 'info'"
      />

      <!-- Component ID -->
      <Input
        v-model="componentId"
        label="Component ID"
        placeholder="CustomComponent-O0gTH"
        :message="componentIdError || 'The ID of the Langflow component that handles audio input'"
        :message-type="componentIdError ? 'error' : 'info'"
      />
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
  }
});

const emit = defineEmits(['success', 'close']);

const showAlert = useAlert;
const dialogRef = ref(null);
const isSubmitting = ref(false);

// Form data
const endpointName = ref('Voice to Text');
const endpointUrl = ref('');
const componentId = ref('CustomComponent-O0gTH');
const editingHook = ref(null);

// Error states
const endpointNameError = ref('');
const endpointUrlError = ref('');
const componentIdError = ref('');

const isEditing = computed(() => !!editingHook.value);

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
  
  if (!componentId.value.trim()) {
    componentIdError.value = 'Component ID is required';
    isValid = false;
  } else {
    componentIdError.value = '';
  }
  
  return isValid;
};

const resetForm = () => {
  endpointName.value = 'Voice to Text';
  endpointUrl.value = '';
  componentId.value = 'CustomComponent-O0gTH';
  endpointNameError.value = '';
  endpointUrlError.value = '';
  componentIdError.value = '';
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
        endpoint_type: 'voice_to_text',
        component_id: componentId.value,
        enabled: true
      }
    };

    if (isEditing.value) {
      // Update existing endpoint
      hookData.settings = {
        ...editingHook.value.settings,
        endpoint_name: endpointName.value,
        endpoint_url: endpointUrl.value,
        component_id: componentId.value
      };
      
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
    console.error('Voice-to-Text endpoint error:', error);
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
  endpointName.value = hook.settings.endpoint_name || 'Voice to Text';
  endpointUrl.value = hook.settings.endpoint_url || '';
  componentId.value = hook.settings.component_id || 'CustomComponent-O0gTH';
  
  // Clear errors
  endpointNameError.value = '';
  endpointUrlError.value = '';
  componentIdError.value = '';
  
  openDialog();
};

// Expose methods to parent
defineExpose({
  openDialog,
  editEndpoint
});
</script>
