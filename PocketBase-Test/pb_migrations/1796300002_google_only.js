migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  users.passwordAuth.enabled = false;
  users.otp.enabled = false;
  users.createRule = null;
  users.oauth2.enabled = true;
  app.save(users);
}, (app) => {
  const users = app.findCollectionByNameOrId("users");
  users.oauth2.enabled = false;
  users.passwordAuth.enabled = true;
  users.createRule = "@request.body.verified:isset = false";
  app.save(users);
});
