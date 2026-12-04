'use strict';

const musicBackend = (() => {
  const configuredOrigin = window.BOG_MUSIC_BACKEND_URL;
  const localHost = ['127.0.0.1', 'localhost'].includes(location.hostname);
  const backend = new URL(configuredOrigin || location.origin);
  const ready = localHost || backend.protocol === 'https:';
  const client = new PocketBase(backend.origin);
  const users = client.collection('users');
  const items = client.collection('music_items');
  const scope = {requestKey: null};
  const profileKey = 'account-profile';
  const mediaRecords = new Map();
  let fileAccess;
  let stopWatching;
  async function watchLibrary(onChange) {
    const id = owner();
    const unsubscribe = await items.subscribe('*', event => {
      if (event.record?.owner === id) onChange(event.record);
    });
    if (client.authStore.record?.id !== id) await unsubscribe();
    else stopWatching = unsubscribe;
  }

  const signIn = async () => {
    if (!ready) throw new Error('Google sign-in requires HTTPS.');
    const {record} = await users.authWithOAuth2({provider:'google'});
    return {user:record};
  };

  async function restore() {
    if (!ready || !client.authStore.isValid) return null;
    try {
      const {record} = await users.authRefresh();
      return {user:record};
    } catch (error) {
      if (error.status === 401 || error.status === 403) client.authStore.clear();
      throw error;
    }
  }

  function owner() {
    const id = client.authStore.record?.id;
    if (!client.authStore.isValid || !id) throw new Error('Sign in first.');
    return id;
  }

  function filterFor(id, kind, key) {
    return client.filter('owner = {:owner} && kind = {:kind} && itemKey = {:key}', {owner:id, kind, key});
  }

  async function find(id, kind, key) {
    const {items: rows} = await items.getList(1, 1, {...scope, filter:filterFor(id, kind, key)});
    return rows[0];
  }

  async function write(id, kind, itemKey, fields) {
    if (id !== owner()) throw new Error('Account changed.');
    const row = await find(id, kind, itemKey);
    if (id !== owner()) throw new Error('Account changed.');
    return row ? items.update(row.id, fields, scope) :
      items.create({owner:id, kind, itemKey, ...fields}, scope);
  }

  function serialize(row) {
    if (row.audio || row.artwork) mediaRecords.set(row.id, row);
    const payload = {...row.payload};
    if (row.audio) payload.audioPath = row.owner + '/record/' + row.id + '/' + row.audio;
    if (row.artwork && !Object.hasOwn(payload, 'artPath')) payload.artPath = row.owner + '/record/' + row.id + '/' + row.artwork;
    return {kind:row.kind, item_id:row.itemKey, payload, revision:JSON.stringify(payload)};
  }

  async function mediaUrl(path) {
    const [id, name, recordId, filename] = path.split('/');
    if (id !== owner()) throw new Error('Invalid media owner.');
    const row = name === 'record'
      ? mediaRecords.get(recordId) || await items.getOne(recordId, scope)
      : await find(id, 'settings', 'file:' + name);
    if (!row || row.owner !== owner()) return '';
    const file = filename || row.audio || row.artwork;
    if (!file || ![row.audio, row.artwork].includes(file)) return '';
    if (fileAccess?.owner !== id || fileAccess.expires <= Date.now()) {
      const access = {owner:id, expires:Date.now() + 20000};
      access.token = client.files.getToken(scope).catch(error => {
        if (fileAccess === access) fileAccess = null;
        throw error;
      });
      fileAccess = access;
    }
    const token = await fileAccess.token;
    if (!client.authStore.isValid || client.authStore.record?.id !== id) return '';
    return client.files.getURL(row, file, {token});
  }

  async function request(path, method, data) {
    if (path === '/auth/v1/logout?scope=local') {
      if (stopWatching) {
        stopWatching().catch(() => {});
        stopWatching = null;
      }
      mediaRecords.clear();
      fileAccess = null;
      client.authStore.clear();
      return;
    }
    const id = owner();
    const url = new URL(path, location.origin);
    if (url.pathname.startsWith('/storage/v1/object/music-private/')) {
      const [suppliedOwner, name, extra] = url.pathname.slice('/storage/v1/object/music-private/'.length).split('/');
      if (suppliedOwner !== id || extra || !name || !(data instanceof Blob)) throw new Error('Invalid upload.');
      const field = name.endsWith('.mp3') ? 'audio' : 'artwork';
      const file = data instanceof File && data.type ? data : new File([data], name, {
        type:field === 'audio' ? 'audio/mpeg' : data.type || 'image/jpeg'
      });
      return write(id, 'settings', 'file:' + name, {[field]:file});
    }

    if (url.pathname === '/rest/v1/music_profiles') {
      const current = await find(id, 'settings', profileKey);
      if (method === 'GET') return current ? [current.payload] : [];
      const {user_id, ...fields} = data;
      if (user_id && user_id !== id) throw new Error('Invalid profile owner.');
      return write(id, 'settings', profileKey, {payload:{...current?.payload, ...fields}});
    }

    if (url.pathname !== '/rest/v1/music_sync_items') throw new Error('Unknown library request.');
    const params = url.searchParams;
    const kind = params.get('kind')?.startsWith('eq.') ? params.get('kind').slice(3) : null;
    const key = params.get('item_id')?.startsWith('eq.') ? params.get('item_id').slice(3) : null;
    if (method === 'POST') {
      for (const record of [data].flat()) {
        if (record.user_id !== id) throw new Error('Invalid library owner.');
        await write(id, record.kind, record.item_id, {payload:record.payload});
      }
      return;
    }
    if (kind && key) {
      const target = await find(id, kind, key);
      if (!target) return [];
      const row = serialize(target);
      if (method === 'GET') return [row];
      const revision = params.get('revision');
      if (revision && revision !== 'eq.' + row.revision) return [];
      if (data.payload === null) await items.delete(target.id, scope);
      else await items.update(target.id, {payload:data.payload}, scope);
      return [row];
    }
    let filter = client.filter('owner = {:owner}', {owner:id});
    if (kind) filter += client.filter(' && kind = {:kind}', {kind});
    else filter += ' && kind != "playback" && itemKey !~ "file:"';
    const rows = await items.getFullList({...scope, filter, sort:'kind,itemKey'});
    return rows.map(serialize);
  }

  return {signIn, restore, mediaUrl, request, ready, watchLibrary};
})();
