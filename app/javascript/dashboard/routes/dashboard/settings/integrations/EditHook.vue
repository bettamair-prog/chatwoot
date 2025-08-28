<!-- eslint-disable vue/v-slot-style -->
<script>
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import { useIntegrationHook } from 'dashboard/composables/useIntegrationHook';
import { FormKit } from '@formkit/vue';

import NextButton from 'dashboard/components-next/button/Button.vue';

export default {
  components: {
    FormKit,
    NextButton,
  },
  props: {
    integrationId: {
      type: String,
      required: true,
    },
    hook: {
      type: Object,
      required: true,
    },
  },
  emits: ['close'],
  setup(props) {
    const { integration, isHookTypeInbox } = useIntegrationHook(
      props.integrationId
    );

    return { integration, isHookTypeInbox };
  },
  data() {
    return {
      alertMessage: '',
      values: {},
    };
  },
  computed: {
    ...mapGetters({
      uiFlags: 'integrations/getUIFlags',
      dialogFlowEnabledInboxes: 'inboxes/dialogFlowEnabledInboxes',
    }),
    inboxes() {
      return this.dialogFlowEnabledInboxes.map(inbox => ({
        label: inbox.name,
        value: inbox.id,
      }));
    },
    formItems() {
      return this.integration.settings_form_schema;
    },
  },
  mounted() {
    // Seed initial values from hook.settings and inbox
    const base = { ...(this.hook.settings || {}) };
    if (this.isHookTypeInbox && this.hook.inbox?.id) {
      base.inbox = this.hook.inbox.id;
    }
    this.values = base;
  },
  methods: {
    onClose() {
      this.$emit('close');
    },
    buildUpdatePayload() {
      const payload = {
        hook: {
          settings: {},
        },
      };

      payload.hook.settings = Object.keys(this.values).reduce((acc, key) => {
        if (key !== 'inbox') {
          acc[key] = this.values[key];
        }
        return acc;
      }, {});

      this.formItems.forEach(item => {
        if (item.validation?.includes('JSON')) {
          try {
            payload.hook.settings[item.name] = JSON.parse(
              payload.hook.settings[item.name]
            );
          } catch (e) {
            // ignore parse error; FormKit validation should handle invalid JSON
          }
        }
      });

      if (this.isHookTypeInbox && this.values.inbox) {
        payload.hook.inbox_id = this.values.inbox;
      }

      return payload;
    },
    async submitForm() {
      try {
        const data = this.buildUpdatePayload();
        await this.$store.dispatch('integrations/updateHook', {
          hookId: this.hook.id,
          data,
        });
        this.alertMessage = this.$t(
          'INTEGRATION_APPS.EDIT.API.SUCCESS_MESSAGE'
        );
        this.onClose();
      } catch (error) {
        const errorMessage = error?.response?.data?.message;
        this.alertMessage =
          errorMessage || this.$t('INTEGRATION_APPS.EDIT.API.ERROR_MESSAGE');
      } finally {
        useAlert(this.alertMessage);
      }
    },
  },
};
</script>

<template>
  <div class="flex flex-col h-auto overflow-auto integration-hooks">
    <woot-modal-header
      :header-title="integration.name"
      :header-content="integration.short_description"
    />
    <FormKit
      v-model="values"
      type="form"
      form-class="w-full grid gap-4"
      :submit-attrs="{
        inputClass: 'hidden',
        wrapperClass: 'hidden',
      }"
      :incomplete-message="false"
      @submit="submitForm"
    >
      <FormKit v-for="item in formItems" :key="item.name" v-bind="item" />
      <FormKit
        v-if="isHookTypeInbox"
        :options="inboxes"
        type="select"
        name="inbox"
        input-class="reset-base"
        :placeholder="$t('INTEGRATION_APPS.ADD.FORM.INBOX.LABEL')"
        :label="$t('INTEGRATION_APPS.ADD.FORM.INBOX.PLACEHOLDER')"
        validation="required"
        validation-name="Inbox"
      />
      <div class="flex flex-row justify-end w-full gap-2 px-0 py-2">
        <NextButton
          faded
          slate
          type="reset"
          :label="$t('INTEGRATION_APPS.ADD.FORM.CANCEL')"
          @click.prevent="onClose"
        />
        <NextButton
          type="submit"
          :label="$t('INTEGRATION_APPS.EDIT.FORM.SUBMIT')"
          :is-loading="uiFlags.isUpdatingHook"
        />
      </div>
    </FormKit>
  </div>
</template>

<style scoped></style>
