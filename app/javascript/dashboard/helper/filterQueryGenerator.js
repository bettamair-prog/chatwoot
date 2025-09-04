const setArrayValues = item => {
  return item.values[0]?.id ? item.values.map(val => val.id) : item.values;
};

const generateValues = item => {
  if (item.attribute_key === 'content') {
    const values = item.values || '';
    return values.split(',');
  }
  if (Array.isArray(item.values)) {
    return setArrayValues(item);
  }
  if (typeof item.values === 'object') {
    return [item.values.id];
  }
  if (!item.values) {
    return [];
  }
  return [item.values];
};

const generatePayload = data => {
  // Make a copy of data to avoid vue data reactivity issues
  const filters = JSON.parse(JSON.stringify(data));
  // If inbox_id is set to special 'any', drop that condition
  const normalized = filters.filter(item => {
    if (item.attribute_key === 'inbox_id') {
      const vals = Array.isArray(item.values)
        ? item.values
        : item.values
        ? [item.values]
        : [];
      return !vals.includes('any');
    }
    return true;
  });
  let payload = normalized.map(item => {
    // If item key is content, we will split it using comma and return as array
    // FIX ME: Make this generic option instead of using the key directly here
    item.values = generateValues(item);
    return item;
  });

  // For every query added, the query_operator is set default to and so the
  // last query will have an extra query_operator, this would break the api.
  // Setting this to null for all query payload
  if (payload.length) {
    payload[payload.length - 1].query_operator = undefined;
  }
  return { payload };
};

export default generatePayload;
