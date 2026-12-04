migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  // PocketBase also applies the creation rule to first-time OAuth users.
  users.createRule = "@request.body.verified:isset = false";
  app.save(users);
}, (app) => {
  const users = app.findCollectionByNameOrId("users");
  users.createRule = null;
  app.save(users);
});
