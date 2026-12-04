migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  users.authRule = "verified = true";
  users.createRule = "@request.body.verified:isset = false";
  users.updateRule = "id = @request.auth.id && @request.body.verified:changed = false";
  app.save(users);
}, (app) => {
  const users = app.findCollectionByNameOrId("users");
  users.authRule = "";
  users.createRule = "";
  users.updateRule = "id = @request.auth.id";
  app.save(users);
});
