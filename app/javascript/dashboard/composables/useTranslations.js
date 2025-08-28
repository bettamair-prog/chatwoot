import { computed } from 'vue';

/**
 * Composable to extract translation state/content from contentAttributes.
 * @param {Ref|Reactive} contentAttributes - Ref or reactive object containing `translations` property
 * @returns {Object} { hasTranslations, translationContent }
 */
export function useTranslations(contentAttributes) {
  const hasTranslations = computed(() => {
    if (!contentAttributes.value) return false;
    const { translations = {} } = contentAttributes.value;
    return Object.keys(translations || {}).length > 0;
  });

  const translationContent = computed(() => {
    if (!hasTranslations.value) return null;
    const translations = contentAttributes.value.translations || {};
    // Prefer Russian if present to ensure deterministic behavior, else fall back to English, else first available
    if (typeof translations.ru === 'string' && translations.ru.length > 0) {
      return translations.ru;
    }
    if (typeof translations.en === 'string' && translations.en.length > 0) {
      return translations.en;
    }
    const keys = Object.keys(translations);
    return keys.length ? translations[keys[0]] : null;
  });

  return { hasTranslations, translationContent };
}
