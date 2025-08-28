import MessageApi from '../../../../api/inbox/message';

export default {
  async translateMessage({ commit }, { conversationId, messageId, targetLanguage }) {
    try {
      const { data } = await MessageApi.translateMessage(
        conversationId,
        messageId,
        targetLanguage
      );
      // Data includes { id, content, translations }
      if (data && data.translations) {
        commit('UPDATE_MESSAGE_TRANSLATIONS', {
          conversationId,
          messageId,
          translations: data.translations,
        });
      } else if (data && data.content) {
        // fallback if only content provided
        commit('UPDATE_MESSAGE_TRANSLATIONS', {
          conversationId,
          messageId,
          translations: { [targetLanguage]: data.content },
        });
      }
      return data;
    } catch (error) {
      console.error('Translation API error:', error);
      throw error;
    }
  },
  async savePretranslatedMessage({ commit }, { conversationId, messageId, targetLanguage = 'ru', translatedContent }) {
    try {
      const { data } = await MessageApi.translateMessage(
        conversationId,
        messageId,
        targetLanguage,
        translatedContent
      );
      if (data && data.translations) {
        commit('UPDATE_MESSAGE_TRANSLATIONS', {
          conversationId,
          messageId,
          translations: data.translations,
        });
      }
      return data;
    } catch (error) {
      console.error('Pretranslation API error:', error);
      throw error;
    }
  },
};
