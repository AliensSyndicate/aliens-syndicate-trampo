CREATE TABLE profiles(uid TEXT PRIMARY KEY, revision INTEGER NOT NULL DEFAULT 0, server_time INTEGER);
CREATE TABLE preferences(uid TEXT, key TEXT, value TEXT, revision INTEGER, PRIMARY KEY(uid,key));
CREATE TABLE progress(uid TEXT, key TEXT, value TEXT, revision INTEGER, PRIMARY KEY(uid,key));
CREATE TABLE garage(uid TEXT, vehicle TEXT, revision INTEGER, PRIMARY KEY(uid,vehicle));
CREATE TABLE outbox(uid TEXT, op TEXT, revision INTEGER, payload TEXT, PRIMARY KEY(uid,op));
CREATE TABLE revisions(version INTEGER PRIMARY KEY, season TEXT NOT NULL, digest TEXT NOT NULL);
CREATE TABLE content(rev INTEGER, id TEXT, version INTEGER, hash TEXT, path TEXT, size INTEGER, PRIMARY KEY(rev,id));
CREATE TABLE catalogs(rev INTEGER, id TEXT, body TEXT, PRIMARY KEY(rev,id));
PRAGMA user_version=1;
