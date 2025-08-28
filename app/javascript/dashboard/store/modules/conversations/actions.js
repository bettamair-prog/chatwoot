import types from '../../mutation-types';
import ConversationApi from '../../../api/inbox/conversation';
import MessageApi from '../../../api/inbox/message';
import { MESSAGE_STATUS, MESSAGE_TYPE } from 'shared/constants/messages';
import { createPendingMessage } from 'dashboard/helper/commons';
import {
  buildConversationList,
  isOnMentionsView,
  isOnUnattendedView,
  isOnFoldersView,
} from './helpers/actionHelpers';
import messageReadActions from './actions/messageReadActions';
import messageTranslateActions from './actions/messageTranslateActions';
import * as Sentry from '@sentry/vue';

// Simple per-conversation sequential queue for translations
// Ensures we only run one translation request at a time per conversation
const translationQueues = new Map(); // conversationId -> Promise chain
const enqueueTranslation = (conversationId, fn) => {
  const prev = translationQueues.get(conversationId) || Promise.resolve();
  const next = prev
    .then(() => fn())
    .catch(() => {
      // swallow to avoid breaking the chain
    });
  translationQueues.set(conversationId, next);
  return next;
};

export const hasMessageFailedWithExternalError = pendingMessage => {
  // This helper is used to check if the message has failed with an external error.
  // We have two cases
  // 1. Messages that fail from the UI itself (due to large attachments or a failed network):
  //    In this case, the message will have a status of failed but no external error. So we need to create that message again
  // 2. Messages sent from Chatwoot but failed to deliver to the customer for some reason (user blocking or client system down):
  //    In this case, the message will have a status of failed and an external error. So we need to retry that message
  const { content_attributes: contentAttributes, status } = pendingMessage;
  const externalError = contentAttributes?.external_error ?? '';
  return status === MESSAGE_STATUS.FAILED && externalError !== '';
};

// actions
const actions = {
  getConversation: async ({ commit }, conversationId) => {
    try {
      const response = await ConversationApi.show(conversationId);
      commit(types.UPDATE_CONVERSATION, response.data);
      commit(`contacts/${types.SET_CONTACT_ITEM}`, response.data.meta.sender);
    } catch (error) {
      // Ignore error
    }
  },

  fetchAllConversations: async ({ commit, state, dispatch }) => {
    commit(types.SET_LIST_LOADING_STATUS);
    try {
      const params = state.conversationFilters;
      const {
        data: { data },
      } = await ConversationApi.get(params);
      buildConversationList(
        { commit, dispatch },
        params,
        data,
        params.assigneeType
      );
    } catch (error) {
      // Handle error
    }
  },

  fetchFilteredConversations: async ({ commit, dispatch }, params) => {
    commit(types.SET_LIST_LOADING_STATUS);
    try {
      const { data } = await ConversationApi.filter(params);
      buildConversationList(
        { commit, dispatch },
        params,
        data,
        'appliedFilters'
      );
    } catch (error) {
      // Handle error
    }
  },

  emptyAllConversations({ commit }) {
    commit(types.EMPTY_ALL_CONVERSATION);
  },

  clearSelectedState({ commit }) {
    commit(types.CLEAR_CURRENT_CHAT_WINDOW);
  },

  fetchPreviousMessages: async ({ commit, getters, rootGetters }, data) => {
    console.log('[fetchPreviousMessages] Called with data:', data);
    try {
      const {
        data: { meta, payload },
      } = await MessageApi.getPreviousMessages(data);
      console.log('[fetchPreviousMessages] Received payload:', payload.length, 'messages');
      commit(`conversationMetadata/${types.SET_CONVERSATION_METADATA}`, {
        id: data.conversationId,
        data: meta,
      });
      const currentConversation = getters.getConversationById(
        data.conversationId
      );
      // Enrich messages with inbox object so UI can render channel without flicker
      const addInboxObject = msg => {
        try {
          let inboxId =
            msg.inbox_id ||
            msg.inboxId ||
            msg.content_attributes?.inbox_id ||
            msg.content_attributes?.preferred_inbox_id ||
            msg.content_attributes?.attempted_inbox_id;
          // Fallback: if outgoing and no inbox on message, infer from conversation
          if (!inboxId && msg.message_type === MESSAGE_TYPE.OUTGOING) {
            inboxId =
              currentConversation?.preferred_inbox_id ||
              currentConversation?.inbox_id ||
              null;
            if (inboxId) {
              msg.inbox_id = inboxId;
            }
          }
          if (inboxId && !msg.inbox) {
            // Try store first
            let inboxObj = rootGetters['inboxes/getInbox'](inboxId);
            // If store not ready, try deriving from contact_inboxes within the conversation
            if (!inboxObj || !Object.keys(inboxObj).length) {
              const cis =
                currentConversation?.meta?.sender?.contact_inboxes || [];
              const match = cis.find(ci => {
                const ciInboxId = ci.inbox_id || ci.inbox?.id;
                return Number(ciInboxId) === Number(inboxId);
              });
              if (match?.inbox) {
                inboxObj = match.inbox;
              }
            }
            if (inboxObj && Object.keys(inboxObj).length) {
              msg.inbox = inboxObj;
            }
          }
        } catch (e) {}
        return msg;
      };
      const enrichedPayload = Array.isArray(payload)
        ? payload.map(addInboxObject)
        : [];
      
      // Если это merged conversation
      if (data.mergeContactConversations) {
        // Получаем текущий conversation из store
        const currentConversation = getters.getConversationById(data.conversationId);
        
        // Если это первая загрузка (нет сообщений или dataFetched === false), 
        // заменяем все сообщения
        if (!currentConversation || !currentConversation.messages || 
            currentConversation.messages.length === 0 || 
            currentConversation.dataFetched === false) {
          console.log('[fetchPreviousMessages] Using SET_MISSING_MESSAGES for initial merged conversation load');
          commit(types.SET_MISSING_MESSAGES, {
            id: data.conversationId,
            data: enrichedPayload,
          });
        } else {
          // Если уже есть сообщения, добавляем новые к существующим
          console.log('[fetchPreviousMessages] Using SET_MERGED_PREVIOUS_CONVERSATIONS for incremental load');
          commit(types.SET_MERGED_PREVIOUS_CONVERSATIONS, {
            id: data.conversationId,
            data: enrichedPayload,
          });
        }
      } else {
        // Обычная логика для не-merged conversations
        const currentConversation = getters.getConversationById(
          data.conversationId
        );
        const isInitialLoad =
          !currentConversation ||
          !Array.isArray(currentConversation.messages) ||
          currentConversation.messages.length === 0 ||
          currentConversation.dataFetched === false;

        if (isInitialLoad) {
          // Replace messages on first load
          commit(types.SET_MISSING_MESSAGES, {
            id: data.conversationId,
            data: enrichedPayload,
          });
        } else {
          // Prepend older messages on pagination
          commit(types.SET_PREVIOUS_CONVERSATIONS, {
            id: data.conversationId,
            data: enrichedPayload,
          });
        }
      }
      
      if (!payload.length) {
        commit(types.SET_ALL_MESSAGES_LOADED);
      }
    } catch (error) {
      // Handle error
    }
  },

  fetchAllAttachments: async ({ commit }, conversationId) => {
    let attachments = [];

    try {
      const { data } = await ConversationApi.getAllAttachments(conversationId);
      attachments = data.payload;
    } catch (error) {
      // in case of error, log the error and continue
      Sentry.setContext('Conversation', {
        id: conversationId,
      });
      Sentry.captureException(error);
    } finally {
      // we run the commit even if the request fails
      // this ensures that the `attachment` variable is always present on chat
      commit(types.SET_ALL_ATTACHMENTS, {
        id: conversationId,
        data: attachments,
      });
    }
  },

  syncActiveConversationMessages: async (
    { commit, state, dispatch, rootGetters },
    { conversationId }
  ) => {
    const { allConversations, syncConversationsMessages } = state;
    const lastMessageId = syncConversationsMessages[conversationId];
    const selectedChat = allConversations.find(
      conversation => conversation.id === conversationId
    );
    if (!selectedChat) return;
    try {
      const { messages } = selectedChat;
      
      // Check if this is a merged conversation
      const isMerged = selectedChat.meta?.is_merged || false;
      
      // Fetch all the messages after the last message id
      const {
        data: { meta, payload },
      } = await MessageApi.getPreviousMessages({
        conversationId,
        after: lastMessageId,
        mergeContactConversations: isMerged,
      });
      commit(`conversationMetadata/${types.SET_CONVERSATION_METADATA}`, {
        id: conversationId,
        data: meta,
      });
      // Find the messages that are not already present in the store
      let missingMessages = payload.filter(
        message => !messages.find(item => item.id === message.id)
      );
      // Enrich with inbox object for proper channel rendering
      const currentConversation = getters.getConversationById(conversationId);
      missingMessages = missingMessages.map(msg => {
        try {
          const inboxId = msg.inbox_id || msg.inboxId;
          if (inboxId && !msg.inbox) {
            let inboxObj = rootGetters['inboxes/getInbox'](inboxId);
            if (!inboxObj || !Object.keys(inboxObj).length) {
              const cis =
                currentConversation?.meta?.sender?.contact_inboxes || [];
              const match = cis.find(ci => {
                const ciInboxId = ci.inbox_id || ci.inbox?.id;
                return Number(ciInboxId) === Number(inboxId);
              });
              if (match?.inbox) {
                inboxObj = match.inbox;
              }
            }
            if (inboxObj && Object.keys(inboxObj).length) {
              msg.inbox = inboxObj;
            }
          }
        } catch (e) {}
        return msg;
      });
      selectedChat.messages.push(...missingMessages);
      // Sort the messages by created_at
      const sortedMessages = selectedChat.messages.sort((a, b) => {
        return new Date(a.created_at) - new Date(b.created_at);
      });
      commit(types.SET_MISSING_MESSAGES, {
        id: conversationId,
        data: sortedMessages,
      });
      commit(types.SET_LAST_MESSAGE_ID_IN_SYNC_CONVERSATION, {
        conversationId,
        messageId: null,
      });
      dispatch('markMessagesRead', { id: conversationId }, { root: true });
    } catch (error) {
      // Handle error
    }
  },

  setConversationLastMessageId: async (
    { commit, state },
    { conversationId }
  ) => {
    const { allConversations } = state;
    const selectedChat = allConversations.find(
      conversation => conversation.id === conversationId
    );
    if (!selectedChat) return;
    const { messages } = selectedChat;
    const lastMessage = messages.last();
    if (!lastMessage) return;
    commit(types.SET_LAST_MESSAGE_ID_IN_SYNC_CONVERSATION, {
      conversationId,
      messageId: lastMessage.id,
    });
  },

  fetchInitialMessages: async ({ dispatch }, { conversationId, before, mergeContactConversations = false }) => {
    console.log('[fetchInitialMessages] Called with:', { conversationId, before, mergeContactConversations });
    try {
      await dispatch('fetchPreviousMessages', {
        conversationId,
        before,
        mergeContactConversations,
      });
    } catch (error) {
      console.error('[fetchInitialMessages] Error:', error);
      throw error;
    }
  },

  async setActiveChat({ commit, dispatch, getters }, { data, after }) {
    commit(types.SET_CURRENT_CHAT_WINDOW, data);
    commit(types.CLEAR_ALL_MESSAGES_LOADED);
    
    console.log('🔍 setActiveChat called:', {
      dataFetched: data.dataFetched,
      conversationId: data.id,
      hasMessages: data.messages?.length > 0
    });
    
  if (data.dataFetched === undefined) {
      try {
        // Проверяем, нужно ли объединять разговоры контакта
        const contact = data.meta?.sender;
        const shouldMerge = contact && 
          contact.contact_inboxes && 
          contact.contact_inboxes.length > 1;
          
        console.log('🔍 setActiveChat shouldMerge:', shouldMerge);
        
        // Pass 'before' only if messages already exist
        const hasMessages = Array.isArray(data.messages) && data.messages.length > 0;
        await dispatch('fetchPreviousMessages', {
          after,
          before: hasMessages ? data.messages[0].id : undefined,
          conversationId: data.id,
          mergeContactConversations: shouldMerge,
        });
        data.dataFetched = true;

        // Default preferred inbox to last message's channel when not set
        try {
          const conversation = getters.getConversationById(data.id);
          const messages = conversation?.messages || data.messages || [];
          if (!data.preferred_inbox_id && messages.length) {
            const latest = messages.reduce((acc, m) => {
              const accTime = new Date(acc.created_at || acc.createdAt || 0).getTime();
              const mTime = new Date(m.created_at || m.createdAt || 0).getTime();
              return mTime >= accTime ? m : acc;
            }, messages[0]);
            const inboxId =
              latest.inbox_id ||
              latest.inboxId ||
              latest.content_attributes?.preferred_inbox_id ||
              latest.content_attributes?.inbox_id ||
              latest.content_attributes?.attempted_inbox_id ||
              null;
            if (inboxId) {
              commit(types.UPDATE_CONVERSATION, {
                id: data.id,
                preferred_inbox_id: Number(inboxId),
                updated_at: new Date().toISOString(),
              });
            }
          }
        } catch (_) {}
      } catch (error) {
        console.error('🔍 setActiveChat error:', error);
        // Ignore error
      }
    }
  },

  assignAgent: async ({ dispatch }, { conversationId, agentId }) => {
    try {
      const response = await ConversationApi.assignAgent({
        conversationId,
        agentId,
      });
      dispatch('setCurrentChatAssignee', response.data);
    } catch (error) {
      // Handle error
    }
  },

  setCurrentChatAssignee({ commit }, assignee) {
    commit(types.ASSIGN_AGENT, assignee);
  },

  assignTeam: async ({ dispatch }, { conversationId, teamId }) => {
    try {
      const response = await ConversationApi.assignTeam({
        conversationId,
        teamId,
      });
      dispatch('setCurrentChatTeam', { team: response.data, conversationId });
    } catch (error) {
      // Handle error
    }
  },

  setCurrentChatTeam({ commit }, { team, conversationId }) {
    commit(types.ASSIGN_TEAM, { team, conversationId });
  },

  toggleStatus: async (
    { commit },
    { conversationId, status, snoozedUntil = null }
  ) => {
    try {
      const {
        data: {
          payload: {
            current_status: updatedStatus,
            snoozed_until: updatedSnoozedUntil,
          } = {},
        } = {},
      } = await ConversationApi.toggleStatus({
        conversationId,
        status,
        snoozedUntil,
      });
      commit(types.CHANGE_CONVERSATION_STATUS, {
        conversationId,
        status: updatedStatus,
        snoozedUntil: updatedSnoozedUntil,
      });
    } catch (error) {
      // Handle error
    }
  },

  createPendingMessageAndSend: async ({ dispatch, state, rootGetters }, data) => {
    const pendingMessage = createPendingMessage(data);

    // Ensure channel info is present on the pending message to prevent
    // 'Unknown Channel' flashes in the UI separators.
    try {
      const conversation = state.allConversations.find(
        c => c.id === data.conversationId
      );
      const sendingInboxId =
        data.preferred_inbox_id ??
        conversation?.preferred_inbox_id ??
        conversation?.inbox_id ?? null;

      if (sendingInboxId) {
        // Attach both inbox_id and the full inbox object so the UI has name and type
        pendingMessage.inbox_id = sendingInboxId;
        const inboxObj = rootGetters['inboxes/getInbox'](sendingInboxId);
        if (inboxObj && Object.keys(inboxObj).length) {
          pendingMessage.inbox = inboxObj;
        }
      }
    } catch (e) {
      // Non-fatal; if enrichment fails, sending proceeds.
    }

    dispatch('sendMessageWithData', pendingMessage);
  },

  sendMessageWithData: async ({ commit, rootGetters, getters }, pendingMessage) => {
    const { conversation_id: conversationId, id } = pendingMessage;
    try {
      commit(types.ADD_MESSAGE, {
        ...pendingMessage,
        status: MESSAGE_STATUS.PROGRESS,
      });
      const response = hasMessageFailedWithExternalError(pendingMessage)
        ? await MessageApi.retry(conversationId, id)
        : await MessageApi.create(pendingMessage);
      // Enrich server response with inbox object for immediate channel rendering
      const serverMsg = { ...response.data };
      try {
        const inboxId = serverMsg.inbox_id || serverMsg.inboxId;
        if (inboxId && !serverMsg.inbox) {
          let inboxObj = rootGetters['inboxes/getInbox'](inboxId);
          if (!inboxObj || !Object.keys(inboxObj).length) {
            const currentConversation = getters.getConversationById(conversationId);
            const cis = currentConversation?.meta?.sender?.contact_inboxes || [];
            const match = cis.find(ci => {
              const ciInboxId = ci.inbox_id || ci.inbox?.id;
              return Number(ciInboxId) === Number(inboxId);
            });
            if (match?.inbox) {
              inboxObj = match.inbox;
            }
          }
          if (inboxObj && Object.keys(inboxObj).length) {
            serverMsg.inbox = inboxObj;
          }
        }
      } catch (e) {}
      commit(types.ADD_MESSAGE, {
        ...serverMsg,
        status: MESSAGE_STATUS.SENT,
      });
      commit(types.ADD_CONVERSATION_ATTACHMENTS, {
        ...serverMsg,
        status: MESSAGE_STATUS.SENT,
      });
    } catch (error) {
      const errorMessage = error.response
        ? error.response.data.error
        : undefined;
      commit(types.ADD_MESSAGE, {
        ...pendingMessage,
        meta: {
          error: errorMessage,
        },
        status: MESSAGE_STATUS.FAILED,
      });
      throw error;
    }
  },

  addMessage({ commit, rootGetters, getters }, message) {
    // Hydrate inbox for realtime messages if missing
    try {
      let inboxId =
        message.inbox_id ||
        message.inboxId ||
        message.content_attributes?.inbox_id ||
        message.content_attributes?.preferred_inbox_id ||
        message.content_attributes?.attempted_inbox_id;
      if (!inboxId && message.message_type === MESSAGE_TYPE.OUTGOING) {
        const convo = getters.getConversationById(message.conversation_id);
        inboxId =
          convo?.preferred_inbox_id ||
          convo?.inbox_id ||
          null;
        if (inboxId) message.inbox_id = inboxId;
      }
      if (inboxId && !message.inbox) {
        const inboxObj = rootGetters['inboxes/getInbox'](inboxId);
        if (inboxObj && Object.keys(inboxObj).length) {
          message.inbox = { ...inboxObj };
          // Для API каналов добавляем api_medium из additional_attributes
          if (inboxObj.channel_type === 'Channel::Api' && inboxObj.channel?.additional_attributes?.api_medium) {
            message.inbox.api_medium = inboxObj.channel.additional_attributes.api_medium;
          }
        }
      }
    } catch (e) {}
    commit(types.ADD_MESSAGE, message);
    if (message.message_type === MESSAGE_TYPE.INCOMING) {
      commit(types.SET_CONVERSATION_CAN_REPLY, {
        conversationId: message.conversation_id,
        canReply: true,
      });
      commit(types.ADD_CONVERSATION_ATTACHMENTS, message);
    }
  },

  updateMessage({ commit }, message) {
    commit(types.ADD_MESSAGE, message);
  },

  deleteMessage: async function deleteLabels(
    { commit },
    { conversationId, messageId }
  ) {
    try {
      const { data } = await MessageApi.delete(conversationId, messageId);
      commit(types.ADD_MESSAGE, data);
      commit(types.DELETE_CONVERSATION_ATTACHMENTS, data);
    } catch (error) {
      throw new Error(error);
    }
  },

  deleteConversation: async ({ commit, dispatch }, conversationId) => {
    try {
      await ConversationApi.delete(conversationId);
      commit(types.DELETE_CONVERSATION, conversationId);
      dispatch('conversationStats/get', {}, { root: true });
    } catch (error) {
      throw new Error(error);
    }
  },

  addConversation({ commit, state, dispatch, rootState }, conversation) {
    const { currentInbox, appliedFilters } = state;
    const {
      inbox_id: inboxId,
      meta: { sender },
    } = conversation;
    const hasAppliedFilters = !!appliedFilters.length;
    const isMatchingInboxFilter =
      !currentInbox || Number(currentInbox) === inboxId;
    if (
      !hasAppliedFilters &&
      !isOnFoldersView(rootState) &&
      !isOnMentionsView(rootState) &&
      !isOnUnattendedView(rootState) &&
      isMatchingInboxFilter
    ) {
      commit(types.ADD_CONVERSATION, conversation);
      dispatch('contacts/setContact', sender);
    }
  },

  addMentions({ dispatch, rootState }, conversation) {
    if (isOnMentionsView(rootState)) {
      dispatch('updateConversation', conversation);
    }
  },

  addUnattended({ dispatch, rootState }, conversation) {
    if (isOnUnattendedView(rootState)) {
      dispatch('updateConversation', conversation);
    }
  },

  updateConversation({ commit, dispatch }, conversation) {
    const {
      meta: { sender },
    } = conversation;
    commit(types.UPDATE_CONVERSATION, conversation);

    dispatch('conversationLabels/setConversationLabel', {
      id: conversation.id,
      data: conversation.labels,
    });

    dispatch('contacts/setContact', sender);
  },

  updateConversationLastActivity(
    { commit },
    { conversationId, lastActivityAt }
  ) {
    commit(types.UPDATE_CONVERSATION_LAST_ACTIVITY, {
      lastActivityAt,
      conversationId,
    });
  },

  setChatStatusFilter({ commit }, data) {
    commit(types.CHANGE_CHAT_STATUS_FILTER, data);
  },

  setChatSortFilter({ commit }, data) {
    commit(types.CHANGE_CHAT_SORT_FILTER, data);
  },

  updateAssignee({ commit }, data) {
    commit(types.UPDATE_ASSIGNEE, data);
  },

  updateConversationContact({ commit }, data) {
    if (data.id) {
      commit(`contacts/${types.SET_CONTACT_ITEM}`, data);
    }
    commit(types.UPDATE_CONVERSATION_CONTACT, data);
  },

  setActiveInbox({ commit }, inboxId) {
    commit(types.SET_ACTIVE_INBOX, inboxId);
  },

  muteConversation: async ({ commit }, conversationId) => {
    try {
      await ConversationApi.mute(conversationId);
      commit(types.MUTE_CONVERSATION);
    } catch (error) {
      //
    }
  },

  unmuteConversation: async ({ commit }, conversationId) => {
    try {
      await ConversationApi.unmute(conversationId);
      commit(types.UNMUTE_CONVERSATION);
    } catch (error) {
      //
    }
  },

  sendEmailTranscript: async (_, { conversationId, email }) => {
    try {
      await ConversationApi.sendEmailTranscript({ conversationId, email });
    } catch (error) {
      throw new Error(error);
    }
  },

  updateCustomAttributes: async (
    { commit },
    { conversationId, customAttributes }
  ) => {
    try {
      const response = await ConversationApi.updateCustomAttributes({
        conversationId,
        customAttributes,
      });
      const { custom_attributes } = response.data;
      commit(types.UPDATE_CONVERSATION_CUSTOM_ATTRIBUTES, custom_attributes);
    } catch (error) {
      // Handle error
    }
  },

  setConversationFilters({ commit }, data) {
    commit(types.SET_CONVERSATION_FILTERS, data);
  },

  clearConversationFilters({ commit }) {
    commit(types.CLEAR_CONVERSATION_FILTERS);
  },

  setChatListFilters({ commit }, data) {
    commit(types.SET_CHAT_LIST_FILTERS, data);
  },

  updateChatListFilters({ commit }, data) {
    commit(types.UPDATE_CHAT_LIST_FILTERS, data);
  },

  assignPriority: async ({ dispatch }, { conversationId, priority }) => {
    try {
      await ConversationApi.togglePriority({
        conversationId,
        priority,
      });

      dispatch('setCurrentChatPriority', {
        priority,
        conversationId,
      });
    } catch (error) {
      // Handle error
    }
  },

  setCurrentChatPriority({ commit }, { priority, conversationId }) {
    commit(types.ASSIGN_PRIORITY, { priority, conversationId });
  },

  setContextMenuChatId({ commit }, chatId) {
    commit(types.SET_CONTEXT_MENU_CHAT_ID, chatId);
  },

  getInboxCaptainAssistantById: async ({ commit }, conversationId) => {
    try {
      const response = await ConversationApi.getInboxAssistant(conversationId);
      commit(types.SET_INBOX_CAPTAIN_ASSISTANT, response.data);
    } catch (error) {
      // Handle error
    }
  },

  ...messageReadActions,
  ...messageTranslateActions,

  async translateMissingInConversation({ state, dispatch }, { conversationId, targetLanguage }) {
    const conversation = state.allConversations.find(c => c.id === conversationId);
    if (!conversation || !Array.isArray(conversation.messages)) return;
    const messages = conversation.messages || [];
    const tasks = [];
    messages.forEach(m => {
      const has = (m.translations && m.translations[targetLanguage]) ||
        (m.content_attributes && m.content_attributes.translations && m.content_attributes.translations[targetLanguage]);
      const isPrivate = m.private === true;
      const hasPlainText = typeof m.content === 'string' && m.content.trim().length > 0;
      const emailHtml = m.content_attributes?.email?.html_content?.full;
      const emailText = m.content_attributes?.email?.text_content?.full;
      const hasEmailText = !!(emailHtml || emailText);
      const hasTranslatable = hasPlainText || hasEmailText;
      if (!has && hasTranslatable && !isPrivate) {
        tasks.push(() =>
          enqueueTranslation(conversationId, () =>
            dispatch('translateMessage', { conversationId, messageId: m.id, targetLanguage })
          )
        );
      }
    });
    // Kick off tasks; each task returns a promise already chained per conversation
    for (const run of tasks) {
      // eslint-disable-next-line no-await-in-loop
      await run();
    }
  },

  setConversationAutoTranslate: async ({ commit }, { conversationId, autoTranslateEnabled }) => {
    console.log('🚀 setConversationAutoTranslate action called:', { conversationId, autoTranslateEnabled });
    try {
      console.log('🚀 Calling ConversationApi.toggleAutoTranslate...');
      const result = await ConversationApi.toggleAutoTranslate({ conversationId, autoTranslateEnabled });
      console.log('🚀 API call successful, result:', result);
      
      console.log('🚀 Committing SET_CONVERSATION_AUTO_TRANSLATE...');
      commit(types.SET_CONVERSATION_AUTO_TRANSLATE, { conversationId, autoTranslateEnabled });
      console.log('🚀 Commit successful');
      
      return result;
    } catch (error) {
      // Handle error if needed
      console.error('🚀 Failed to set auto translate:', error);
      throw error;
    }
  },

  async setPreferredInbox({ commit, state }, { conversationId, preferredInboxId }) {
    // Optimistic update: immediately reflect selection in UI
    const current = state.allConversations.find(c => c.id === conversationId);
    const previousPreferred = current ? current.preferred_inbox_id : null;

    // Bump updated_at to bypass out-of-order guard in mutation
    const optimisticPayload = {
      id: conversationId,
      preferred_inbox_id: preferredInboxId,
      updated_at: new Date().toISOString(),
    };

    commit(types.UPDATE_CONVERSATION, optimisticPayload);
    console.log('🔧 Store action: optimistic commit preferred_inbox_id =', preferredInboxId);

    try {
      const response = await ConversationApi.setPreferredInbox(conversationId, preferredInboxId);
      // Treat any 2xx as success; some endpoints may return 204 with no body
      const ok = response && String(response.status).startsWith('2');
      const serverPreferred = response?.data?.preferred_inbox_id ?? preferredInboxId;

      if (!ok) {
        throw new Error(`Non-2xx status: ${response?.status}`);
      }

      // Ensure store matches server echo (in case server coerces types)
      commit(types.UPDATE_CONVERSATION, {
        id: conversationId,
        preferred_inbox_id: serverPreferred,
        updated_at: new Date().toISOString(),
      });
      console.log('🔧 Store action: server confirm preferred_inbox_id =', serverPreferred);
      return { preferred_inbox_id: serverPreferred };
    } catch (error) {
      // Revert optimistic change on failure
      commit(types.UPDATE_CONVERSATION, {
        id: conversationId,
        preferred_inbox_id: previousPreferred ?? null,
        updated_at: new Date().toISOString(),
      });
      console.error('🔧 Store action: Failed to set preferred inbox, reverted. Error:', error);
      throw error;
    }
  },
};

export default actions;
