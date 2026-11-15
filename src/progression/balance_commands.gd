class_name BalanceCommands
extends RefCounted
## Debug console command `balance`: the numbers of one life (BalanceTable).


static func register() -> void:
	DebugConsole.register("balance", func(a: PackedStringArray) -> String:
		var section := ""
		var species := &"fire"
		for arg in a:
			if arg in BalanceTable.SECTIONS:
				section = arg
			elif ContentRegistry.get_def("dragons", StringName(arg)) != null:
				species = StringName(arg)
			else:
				return "Unknown %s: a section (%s) or a species" % [arg, ", ".join(BalanceTable.SECTIONS)]
		return BalanceTable.describe(section, species),
		"balance [section] [species]: the numbers of one life as tables (sections: %s)" % ", ".join(BalanceTable.SECTIONS))
