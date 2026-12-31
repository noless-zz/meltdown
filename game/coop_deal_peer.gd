class_name CoopDealPeer
extends RefCounted

## What `CoopStationDeals` knows of one other pilot of the lobby (#3336, COOP-8).

var id: int = 0
var name: String = ""
## Whether this pilot, not that one, goes first in a deal of the two.
var first: bool = false
## Their lasting number; `StorySeed.NONE` until they said it.
var number: int = StorySeed.NONE
## The newest question put to them, 0 when one is due, and whether they answered it.
var asked: int = 0
var answered: bool = false
## Their deal that waits for this pilot, as they last said.
var pending: int = StorySeed.NONE
## The agreed list under way with them, or null, the number of its deal, and whether
## this pilot's goods are set aside for it.
var list: CoopLobbyDeal = null
var deal_number: int = StorySeed.NONE
var aside: bool = false


static func of(player: CoopLobbyPlayer, my_id: int) -> CoopDealPeer:
	var peer: CoopDealPeer = CoopDealPeer.new()
	peer.id = player.id
	peer.name = player.name
	peer.first = my_id < player.id
	return peer


## The list under way as this pilot's save takes it.
func deal() -> PilotDeal:
	return PilotDeal.of(deal_number, number, DealGoods.of(list.own.components, list.own.miners),
		DealGoods.of(list.others.components, list.others.miners))
