class_name TestRoom
extends SceneTree
# Verifies:
# - 50 unique official-format reserved bot usernames (a-z0-9._, max 16 chars)
# - 90 s room fill default, natural trickle, human displacing waiting bots, solo handoff
# - Dedicated server room completion with bots that drive physically & earn real job money
const Client = preload("../net/client.gd")
const Names = preload("../net/names.gd")
const Match = preload("../net/match.gd")
const PORT := 7813
var failed := false

func check(good: bool,what: String,detail: Variant = "") -> void:
	failed = failed or not good
	print("%s %s %s" % ["PASS" if good else "FAIL",what,detail])

func _initialize() -> void:
	run()

func check_names() -> void:
	var seen := {}
	var bad := []
	var max_len := 0
	for n: String in Names.ALL:
		max_len = maxi(max_len,n.length())
		if not Names.is_valid_format(n) or seen.has(n) or Names.is_available_for_user(n):
			bad.append(n)
		seen[n] = true
	check(Names.ALL.size()==50 and bad.is_empty() and max_len<=16,"50 unique official-format reserved bot usernames",[Names.ALL.size(),max_len,bad])
	check(Names.is_available_for_user("novo.piloto_99"),"valid non-reserved username is allowed")
	check(not Names.is_available_for_user("nome com espaco"),"spaces rejected in official usernames")
	check(not Names.is_available_for_user("usuario_muito_longo_123"),"over-16-char usernames rejected")
	check(not Names.is_available_for_user(".invalido"),"leading dot rejected")
	check(not Names.is_available_for_user("duplo..ponto"),"double separator rejected")

func check_match_rules() -> void:
	var m := Match.new()
	check(is_equal_approx(m.fill,90.0),"default room wait is 90 seconds (1m30s)",m.fill)
	m.handoff_solo = true
	var handoffs := []
	m.solo_handoff.connect(func(peer,bot_names): handoffs.append([peer,bot_names]))
	var p1 := m.join(1,"token_human_01","hatch")
	check(p1!=null and p1.name<Names.ALL.size(),"human receives official-format name from same pool")
	for i in 890:
		m.step(0.1)
	check(handoffs.is_empty(),"no solo handoff before 90 seconds",m.waited)
	var mid_bots: int = m.present().filter(func(p): return p.bot).size()
	check(mid_bots>0 and mid_bots<=9,"bots trickle in during final seconds",mid_bots)
	for i in 20:
		m.step(0.1)
	check(handoffs.size()==1 and handoffs[0][0]==1 and handoffs[0][1].size()==9,"lone human handed off to local play with 9 bots",[handoffs.size(),handoffs[0][1].size() if not handoffs.is_empty() else 0])

	# Verify a real human displaces a waiting bot during trickle window.
	var m2 := Match.new()
	m2.fill = 10.0
	m2.handoff_solo = true
	m2.join(10,"tok_a_123456","hatch")
	for i in 95:
		m2.step(0.1)
	var p2 := m2.join(20,"tok_b_123456","sedan")
	check(p2!=null and m2.humans().size()==2,"real human joins or displaces waiting bot",[m2.humans().size(),m2.present().size()])
	for i in 10:
		m2.step(0.1)
	check(m2.phase==Match.Phase.LOADING and m2.present().size()==10,"2+ humans launch dedicated server with 8 bots",[m2.phase,m2.present().size()])

func run() -> void:
	check_names()
	check_match_rules()
	var router = preload("../services/scene_router.gd")
	router.unlocked = true
	# Force solo=0 so the dedicated server hosts this automated test room.
	var server := OS.create_process(OS.get_executable_path(),["--headless","--path",ProjectSettings.globalize_path("res://"),"res://net/server.tscn","--","port=%d"%PORT,"fill=2","minutes=1.8","solo=0"])
	await create_timer(2.5).timeout
	var net := Client.new()
	root.add_child(net)
	net.join("127.0.0.1:%d"%PORT)
	var until := Time.get_ticks_msec()+30000
	while net.phase==Client.Phase.WAITING and Time.get_ticks_msec()<until:
		await process_frame
	var named: Array = range(10).filter(func(i): return net.who(i)!="")
	var unique_names := {}
	for i in 10:
		if net.who(i)!="":
			unique_names[net.who(i)] = true
	check(net.phase!=Client.Phase.WAITING and named.size()==10 and unique_names.size()==10,"all 10 seats have distinct official-format names",[net.phase,named.size(),unique_names.size()])
	router.session = net
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var present := net.rivals.size()==9
	for seat: int in net.rivals:
		var rival = net.rivals[seat].car
		present = present and rival.is_visible_in_tree() and rival.position.distance_to(Match.Grid.place(net.places[seat]).origin)<0.2
	check(present,"all nine rivals on the first frame of the network game")
	while net.phase!=Client.Phase.RUNNING and Time.get_ticks_msec()<until+40000:
		await process_frame
	await create_timer(3).timeout
	var from := {}
	for seat: int in net.rivals:
		from[seat] = net.rivals[seat].car.position
	await create_timer(28).timeout
	var gone: int = net.rivals.keys().filter(func(k): return net.rivals[k].car.visible and net.rivals[k].car.position.distance_to(from[k])>30).size()
	check(net.rivals.size()==9 and gone>=6,"the phone sees bots drive with real physics",[net.rivals.size(),gone])
	while net.phase!=Client.Phase.OVER and Time.get_ticks_msec()<until+150000:
		await process_frame
	await create_timer(1).timeout
	var paid := 0
	for seat in 10:
		paid += int(seat!=net.seat and net.desk.purses[seat]>0)
	check(net.phase==Client.Phase.OVER and paid>=1,"bots complete real pickup/dropoff jobs and earn money",[paid,Array(net.desk.purses)])
	net.quit()
	OS.kill(server)
	quit(int(failed))
