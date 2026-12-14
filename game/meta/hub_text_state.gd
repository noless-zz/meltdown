class_name HubTextState
extends RefCounted

## What the hub text is showing and where its selection is (#1992): the page,
## the station in use, the selected row, the Workbench's face and the Fitting
## Bay's slot, plus the names of the rows' actions. View state only, never
## saved and never simulation state (MP-2). Split from `HubText`, which extends
## it, to keep that file short; `HubText.ACTION_CRAFT` and the like still name
## these constants.

const ACTION_CRAFT: String = "craft"
const ACTION_FIT: String = "fit"
## Takes an upgrade fitted elsewhere into the row's slot (#1336).
const ACTION_MOVE: String = "move"
const ACTION_LAUNCH: String = "launch"
## Launch while a run waits: asks before scrapping it (#1547); a second confirm launches.
const ACTION_LAUNCH_ASK: String = "launch_ask"
const ACTION_RESUME: String = "resume"
## Unmounts every fitted upgrade at once (#1357).
const ACTION_STRIP: String = "strip"
## Switches the Workbench between its tree and its Parts Locker (#1413).
const ACTION_FACE: String = "face"
## A row of a station whose rows come from outside the meta layer (`HubOutside`, #2297).
const ACTION_OUTSIDE: String = "outside"
## The actions whose press only changes what a station shows, never the model:
## a Fitting Bay slot's item list, the Workbench's other face and an outside
## station's rows (whose provider changes no model either).
const VIEW_ACTIONS: Array[String] = ["slot", ACTION_FACE, ACTION_OUTSIDE]
## Upgrade kind that fits each slot kind; a kind not listed offers no upgrade.
## A part slot (#1094) takes only upgrades of its own kind.
const FITS: Dictionary[String, String] = {"primary": "weapon", "secondary": "secondary", "utility": "module",
	"shield": "shield", "hull": "hull", "engine": "engine"}

var model: HubModel
## Index into `model.pages()` of the page shown.
var page: int = 0
## Index among the current page's selectable rows; -1 when it has none.
var row: int = 0
## The station in use (a key of `HubStationPages.STATIONS`), or "" for the pages.
var station: String = ""
## The loadout section the last successful launch press gave; {} before one.
var launched: Dictionary = {}
## The action the last successful resume press gave (`{"resume": true}`); {} before one.
var resumed: Dictionary = {}
## Index into the rows (`lines()` without the title) of the first one shown.
var top: int = 0
## The Fitting Bay's chosen slot (`HubFitBay`, #1366), or "" while picking one.
var fit_slot: String = ""
## The Workbench's face (`HubLocker.TREE` or `LOCKER`); view state, never saved.
var face: String = HubLocker.TREE
## The station's rows and the tree's layout between steps (#1537, #1568).
var keep: HubTextKeep = HubTextKeep.new()
## The node the Workbench tree's window stays on while the aim selects (#1710),
## or null to follow the selection: a window that scrolled to each node the aim
## reached slid the next node under the ray, and the selection with it.
var window_on: Variant = null
## Station id to the object that gives an outside station its title and rows
## (`HubOutside`, #2297); a station with none shows no rows.
var outside: Dictionary[String, Object] = {}
