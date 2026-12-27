extends RefCounted

func sync(db: RefCounted, identity: RefCounted) -> bool:
	var uid: String = identity.current_uid()
	if uid == "":
		return true # No applicable account operations before identity is defined.
	if not preload("environment.gd").development() or uid != "local-test":
		return false
	return preload("profile_repository.gd").enqueue(db, uid, "initial-profile", 1, "{}")
