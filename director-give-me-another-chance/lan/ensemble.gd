extends RefCounted
## 一人一只手。房主维护双手连线与初始抓点的相对变换，松手时结束本次合抬。
var room
var stage
var held
var partner_hand := Vector2.ZERO
var last_hand_age := 0.0
var start_axis := Vector2.ZERO
var anchor := Transform2D.IDENTITY
var token := 0
var outgoing := 0
var watching := false
var lifted_crate := false
var last_read := []
var book_serial := 0
var received_book := -1

func _init(session) -> void:
	room=session
	stage=session.stage

func request(item,part:int) -> void:
	if held or part not in [0,1] or not item.net_taken or part in stage.props.bindings: return
	var point:Vector2=stage.body.controls[part]
	if room.guest:
		room._send(["assist",room.epoch,str(item.name),part,point])
	elif room.world.leases.has(str(item.name)):
		# 来客先拿起时，请对方报告已有的抓点。
		room._send(["where",room.epoch,str(item.name),part,point])

func _begin(item,local:int,other:Vector2) -> void:
	if room.guest or held or local not in [0,1] or item.occupied or item.guest_hand>=0: return
	var here:Vector2=stage.body.controls[local]
	if item.distance(here)>38 or item.distance(other)>38 or here.distance_to(other)<16: return
	if item.grips.is_empty():
		if local in stage.props.bindings or not item.net_taken: return
		item.net_taken=false
		room.world.leases.erase(str(item.name))
		_attach(item,local)
	elif item.grips.size()!=1 or item.grips[0]!=local: return
	outgoing+=1
	token=outgoing
	held=item
	item.shared=true
	lifted_crate=false
	last_hand_age=0
	partner_hand=other
	start_axis=other-here
	anchor=Transform2D(start_axis.angle(),(here+other)*0.5).affine_inverse()*item.transform
	item.resting=false
	stage.props.clear_offer()

func _attach(item,part:int) -> void:
	room.world.suppress=true
	stage.props._attach(item,part)
	room.world.suppress=false

func end(notify:=true) -> void:
	if not held: return
	var item=held
	held=null
	item.shared=false
	if notify: room._send(["unpair",room.epoch,token])
	if not item.grips.is_empty(): stage.props.drop(item)
	item.net_taken=false
	item.resting=false
	stage.props.clear_offer()

func solve(item,dt:float) -> void:
	if room.guest or item.grips.is_empty(): return
	last_hand_age+=dt
	if last_hand_age>1.5:
		end()
		return
	var a:Vector2=stage.body.controls[item.grips[0]]
	var b:=partner_hand
	var axis:=b-a
	if axis.length()>start_axis.length()+135:
		end()
		return
	var turn:=clampf(start_axis.angle_to(axis),-0.86,0.86)
	var aim:=Transform2D(start_axis.angle()+turn,(a+b)*0.5)*anchor
	var before:Vector2=item.position
	item.rotation=aim.get_rotation()
	var ext:Vector2=item.extent()
	item.position.x=clampf(aim.origin.x,162+stage.body.extension_left+ext.x,1438+stage.props.SPAN-ext.x)
	item.position.y=clampf(aim.origin.y,100+ext.y,stage.props._bed(item,before.y+ext.y)-ext.y)
	item.velocity=(item.position-before)/maxf(0.001,dt)
	item.resting=false
	if item.name==&"Crate" and item.position.y<item.lift_start-28 and not lifted_crate:
		lifted_crate=true
		stage.props._mark(2)
		room._send(["crate_lifted",room.epoch,token])

func _letter(): return stage.props.get_node("Letter")

func may_read() -> bool:
	return watching and _letter().net_taken and not stage.detail.visible

func capture_page(view) -> void:
	var page=_letter()
	book_serial+=1
	last_read=["book",room.epoch,Vector3(page.tear,page.pull,page.unfold),view.glove,view.gaze,view.gesture,view.seen.duplicate(true),book_serial]

func tick() -> void:
	if held and not held.grips.is_empty():
		var point:Vector2=stage.body.controls[held.grips[0]]
		room._send(["lift",room.epoch,token,point if room.guest else room.world._state(held)],false)
	var detail=stage.detail
	if detail.item!=_letter() or not detail.view:
		if not last_read.is_empty():
			room._send(last_read)
			book_serial+=1
			room._send(["book_closed",room.epoch,book_serial])
			last_read=[]
		return
	capture_page(detail.view)
	room._send(last_read,false)

func read_book(p:Array) -> void:
	if p.size()!=8 or not p[7] is int or p[7]<=received_book or not p[2] is Vector3 or not p[2].is_finite() or not p[3] is Vector2 or not p[4] is Vector2 or not p[3].is_finite() or not p[4].is_finite() or not p[5] is int or not p[6] is Array: return
	var page=_letter()
	if not page.net_taken and page.grips.is_empty() and page!=held: return
	received_book=p[7]
	watching=true
	var state:Vector3=p[2].clamp(Vector3.ZERO,Vector3.ONE)
	page.tear=maxf(page.tear,state.x)
	if page.tear==1: page.pull=maxf(page.pull,state.y)
	if page.pull==1: page.unfold=maxf(page.unfold,state.z)
	page.queue_redraw()
	if stage.detail.item==page and stage.detail.view:
		stage.detail.view.partner_read(p[3],p[4],p[5],p[6])

func receive(p:Array) -> void:
	if p.size()<2 or p[1]!=room.epoch or stage.menu: return
	match p[0]:
		"book": read_book(p)
		"book_closed":
			if p.size()!=3 or not p[2] is int or p[2]<=received_book: return
			received_book=p[2]
			watching=false
			if stage.detail.item==_letter() and stage.detail.view: stage.detail.view.partner_tool=-1
		"unpair":
			if p.size()==3 and p[2]==token: end(false)
		"crate_lifted":
			if room.guest and p.size()==3 and p[2]==token and held and held.name==&"Crate": stage.props._mark(2)
		"lift":
			if p.size()!=4 or not held or token!=p[2]: return
			if room.guest: room.world._apply(held,p[3])
			elif p[3] is Vector2 and p[3].is_finite():
				last_hand_age=0
				partner_hand=p[3]
		"assist", "where", "point", "paired":
			if held or p.size()<5 or not p[3] is int or p[3] not in [0,1]: return
			var item=room.world._find(p[2])
			if not item: return
			if p[0]=="paired":
				if not room.guest or not p[4] is int: return
				if (not item.grips.is_empty() and (item.grips.size()!=1 or item.grips[0]!=p[3])) or (item.grips.is_empty() and not item.net_taken):
					room._send(["unpair",room.epoch,p[4]])
					return
				if item.grips.is_empty():
					if p[3] in stage.props.bindings or item.distance(stage.body.controls[p[3]])>50:
						room._send(["unpair",room.epoch,p[4]])
						return
					item.net_taken=false
					_attach(item,p[3])
				room.world.leases.erase(p[2])
				room.world.pending.erase(p[2])
				token=p[4]
				held=item
				item.shared=true
				item.resting=false
				stage.props.clear_offer()
				return
			if not p[4] is Vector2 or not p[4].is_finite(): return
			if room.guest:
				if p[0]=="where" and item.grips.size()==1 and item.grips[0]<2 and room.world.leases.has(p[2]):
					room._send(["point",room.epoch,p[2],p[3],stage.body.controls[item.grips[0]],item.grips[0]])
				return
			var other:int=p[3]
			if p[0]=="assist" and item.grips.size()==1: _begin(item,item.grips[0],p[4])
			elif p[0]=="point" and p.size()==6 and p[5] is int and p[5] in [0,1] and room.world.leases.has(p[2]):
				other=p[5]
				_begin(item,p[3],p[4])
			if held: room._send(["paired",room.epoch,p[2],other,token])
