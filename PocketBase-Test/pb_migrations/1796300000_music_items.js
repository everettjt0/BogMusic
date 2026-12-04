migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  users.createRule = "";
  app.save(users);
  const owner = "@request.auth.id != '' && owner = @request.auth.id";
  app.save(new Collection({
    name: "music_items",
    type: "base",
    listRule: owner,
    viewRule: owner,
    createRule: "@request.auth.id != '' && @request.body.owner = @request.auth.id",
    updateRule: owner + " && @request.body.owner:changed = false",
    deleteRule: owner,
    fields: [
      {name: "owner", type: "relation", collectionId: users.id, required: true, maxSelect: 1, cascadeDelete: true},
      {name: "kind", type: "select", required: true, maxSelect: 1, values: ["song", "album", "playlist", "playback", "settings"]},
      {name: "itemKey", type: "text", required: true, max: 200},
      {name: "payload", type: "json", maxSize: 2097152},
      {name: "audio", type: "file", protected: true, maxSelect: 1, maxSize: 52428800, mimeTypes: ["audio/mpeg"]},
      {name: "artwork", type: "file", protected: true, maxSelect: 1, maxSize: 10485760, mimeTypes: ["image/jpeg", "image/png", "image/webp"]}
    ],
    indexes: ["CREATE UNIQUE INDEX music_items_owner_key ON music_items (owner, kind, itemKey)"]
  }));
}, (app) => {
  app.delete(app.findCollectionByNameOrId("music_items"));
  const users = app.findCollectionByNameOrId("users");
  users.createRule = null;
  app.save(users);
});
