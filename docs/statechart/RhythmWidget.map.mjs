// Chart labels for both models, RhythmWidgetBefore and RhythmWidget: what the Rhythm widget on Juan's Home Screen shows.

// The actions the reader takes.
export const readerActions = ["LeaveTailnet", "JoinTailnet"];

function screen(v) {
	if (v.drawn === "placeholder") return "gray placeholder";
	if (v.drawn === "sample") return "invented week";
	if (v.drawn === "waiting") return "waiting for the Mac mini";
	if (v.cacheDay === "earlier") {
		if (v.handAtNow) return "yesterday's bloom, hand on today's hour";
		return v.says === "yesterday" ? "yesterday's bloom, says it's yesterday's" : "yesterday's bloom, hand stopped";
	}
	if (v.handAtNow && v.cacheAge >= 2) return "today's bloom, last hours empty";
	return v.says === "as of" ? "today's bloom, says when it's from" : "today's bloom";
}

export function state(v, facts) {
	return `${v.feedAnswers ? "On the tailnet" : "Off the tailnet"}: ${screen(v)}`;
}

export const regionNames = ["Phone", "Widget"];

export function group(v, facts) {
	if (v.drawn === "placeholder" || v.drawn === "waiting") return "No numbers";
	if (v.drawn === "sample") return "Invented numbers";
	return v.cacheDay === "today" ? "Today's numbers" : "Yesterday's numbers";
}
export const groupColors = {
	"No numbers": "#eeeeee",
	"Invented numbers": "#f9d9d3",
	"Today's numbers": "#dcefe6",
	"Yesterday's numbers": "#fbeccb",
};

const STEPS = {
	JoinTailnet: "you rejoin the tailnet",
	LeaveTailnet: "you leave the tailnet",
	Midnight: "midnight passes",
	NextHour: "an hour passes",
	TimelineFromCache: "the widget refreshes without the mini, from its saved copy",
	TimelineFromFeed: "the widget refreshes from the mini",
	TimelineNothingSaved: "the widget refreshes without the mini, with nothing saved",
};
// The first hour after new numbers changes nothing on screen, so the chart doesn't draw it; the step
// that first empties an hour is the second hour without new numbers.
export function step(action, before, after) {
	if (action === "NextHour" && before.cacheAge === 1 && after.cacheAge === 2) return "a second hour passes without new numbers";
	// RefreshPlan.interval: iOS is asked for the next timeline 30 minutes after each one.
	if (action.startsWith("Timeline") && before.drawn !== "placeholder") return `30 minutes later, ${STEPS[action]}`;
	return STEPS[action] ?? action;
}


export function cause(v, facts, invariant) {
	if (invariant === "NoInventedWeek")
		return "the mini doesn't answer and nothing is saved yet, so the widget draws the preview's invented week";
	if (invariant === "NoOtherDayAsToday")
		return "after midnight the mini doesn't answer, so the widget redraws yesterday's saved numbers and moves the hand to today's hour";
	if (invariant === "NoFakeQuietHours")
		return v.source === "feed"
			? "the widget hasn't refreshed in two hours, and its hourly entries keep moving the hand past the last numbers"
			: "the mini doesn't answer, so each refresh redraws the saved numbers and moves the hand to the current hour";
	return null;
}

export function detail(v, facts) {
	const hand = v.handAtNow ? "asOf moved to now" : "asOf stays at the entry's hour";
	return `drawn=${v.drawn} from ${v.source}, cache ${v.cacheDay} ${v.cacheAge}h old, ${hand}, says ${v.says}${v.reloadDue ? ", reload due" : ""}`;
}

export const legend = { works: "Fine before and after", wrong: "Breaks a rule on main", fixed: "Fixed on main (#8)" };
