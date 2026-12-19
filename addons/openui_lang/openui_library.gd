@tool
class_name OpenUILibrary
extends RefCounted
## Component signature registry + validation, ported from lang-core's
## validate-library.ts. A renderer needs this to tell "unknown component" from
## "component with a missing argument", which is most of what spec coverage
## means in practice.

## name -> Array of {name, required, type}
const SIGNATURES := {
	"Stack": [{"name": "children", "required": true, "type": "array"},
		{"name": "direction", "required": false, "type": "string"},
		{"name": "gap", "required": false, "type": "number"},
		{"name": "align", "required": false, "type": "string"},
		{"name": "justify", "required": false, "type": "string"},
		{"name": "wrap", "required": false, "type": "bool"}],
	"Card": [{"name": "children", "required": true, "type": "array"},
		{"name": "variant", "required": false, "type": "string"},
		{"name": "direction", "required": false, "type": "string"},
		{"name": "gap", "required": false, "type": "number"},
		{"name": "align", "required": false, "type": "string"},
		{"name": "justify", "required": false, "type": "string"},
		{"name": "wrap", "required": false, "type": "bool"}],
	"TextContent": [{"name": "text", "required": true, "type": "string"},
		{"name": "size", "required": false, "type": "string"}],
	"Form": [{"name": "name", "required": true, "type": "string"},
		{"name": "buttons", "required": true, "type": "any"},
		{"name": "fields", "required": false, "type": "array"}],
	"FormControl": [{"name": "label", "required": true, "type": "string"},
		{"name": "input", "required": true, "type": "any"},
		{"name": "hint", "required": false, "type": "string"}],
	"Input": [{"name": "name", "required": true, "type": "string"},
		{"name": "placeholder", "required": false, "type": "string"},
		{"name": "type", "required": false, "type": "string"},
		{"name": "rules", "required": false, "type": "object"},
		{"name": "value", "required": false, "type": "string"}],
	"Select": [{"name": "name", "required": true, "type": "string"},
		{"name": "items", "required": true, "type": "array"},
		{"name": "placeholder", "required": false, "type": "string"},
		{"name": "rules", "required": false, "type": "object"},
		{"name": "value", "required": false, "type": "string"},
		{"name": "size", "required": false, "type": "string"}],
	"Button": [{"name": "label", "required": true, "type": "string"},
		{"name": "action", "required": false, "type": "any"},
		{"name": "variant", "required": false, "type": "string"},
		{"name": "type", "required": false, "type": "string"},
		{"name": "size", "required": false, "type": "string"}],
	"Buttons": [{"name": "buttons", "required": true, "type": "array"},
		{"name": "direction", "required": false, "type": "string"}],
	"Tabs": [{"name": "items", "required": true, "type": "array"}],
	"TabItem": [{"name": "value", "required": true, "type": "string"},
		{"name": "trigger", "required": true, "type": "string"},
		{"name": "content", "required": true, "type": "any"}],
	"Table": [{"name": "columns", "required": true, "type": "array"}],
	"Col": [{"name": "label", "required": true, "type": "string"},
		{"name": "data", "required": true, "type": "array"},
		{"name": "type", "required": false, "type": "string"}],
	"BarChart": [{"name": "labels", "required": true, "type": "array"},
		{"name": "series", "required": true, "type": "array"},
		{"name": "variant", "required": false, "type": "string"},
		{"name": "xLabel", "required": false, "type": "string"},
		{"name": "yLabel", "required": false, "type": "string"},
		{"name": "height", "required": false, "type": "number"},
		{"name": "stackGroups", "required": false, "type": "bool"}],
}

## Builtin functions the spec allows as an action.
const BUILTINS := ["ToAssistant", "ToTool", "ToUrl", "ToEvent"]


## Validate one component call node. Returns an Array of error dictionaries
## shaped like {code, message, severity}. Never throws.
static func validate_component(node: Dictionary) -> Array:
	var out: Array = []
	var name_s: String = str(node.get("name", ""))
	if not SIGNATURES.has(name_s):
		out.append({"code": "unknown-component",
			"message": "unknown component %s" % name_s, "severity": "error"})
		return out

	var sig: Array = SIGNATURES[name_s]
	var args: Array = node.get("args", [])

	if args.size() > sig.size():
		out.append({"code": "excess-args",
			"message": "%s takes at most %d arguments, got %d" % [name_s, sig.size(), args.size()],
			"severity": "warning"})

	for i in range(sig.size()):
		var p: Dictionary = sig[i]
		if not p.get("required", false):
			continue
		if i >= args.size():
			out.append({"code": "missing-required",
				"message": "%s is missing required argument '%s' (position %d)"
					% [name_s, p.get("name", "?"), i],
				"severity": "error"})
			continue
		var a: Dictionary = args[i]
		if a.get("k") == "Null":
			out.append({"code": "null-required",
				"message": "%s argument '%s' is required but is null"
					% [name_s, p.get("name", "?")],
				"severity": "error"})
			continue
		var want: String = str(p.get("type", "any"))
		var got: String = _kind_to_type(str(a.get("k", "")))
		if want != "any" and got != "any" and want != got:
			out.append({"code": "type-mismatch",
				"message": "%s argument '%s' expects %s, got %s"
					% [name_s, p.get("name", "?"), want, got],
				"severity": "warning"})
	return out


static func _kind_to_type(k: String) -> String:
	match k:
		"Str":
			return "string"
		"Num":
			return "number"
		"Bool":
			return "bool"
		"Arr":
			return "array"
		"Obj":
			return "object"
		"Ref":
			return "any"      # resolved later
		"StateRef":
			return "any"
		"Comp":
			return "any"
		"Null":
			return "null"
	return "any"


## Walk a statement map and validate every component node in it.
static func validate_document(statements: Dictionary) -> Array:
	var all: Array = []
	for id in statements:
		var node: Dictionary = statements[id]["node"]
		_collect_from(node, all)
	return all


static func _collect_from(node: Dictionary, out: Array) -> void:
	if node.get("k") == "Comp":
		for e in validate_component(node):
			out.append(e)
		for a in node.get("args", []):
			if a is Dictionary:
				_collect_from(a, out)
	elif node.get("k") == "Arr":
		for e in node.get("els", []):
			if e is Dictionary:
				_collect_from(e, out)
	elif node.get("k") == "Obj":
		for pair in node.get("entries", []):
			if pair.size() > 1 and pair[1] is Dictionary:
				_collect_from(pair[1], out)


## Coverage report for the README and the demo: which spec components have a
## builder in the renderer.
static func coverage(implemented: Array) -> Dictionary:
	var have: Array = []
	var missing: Array = []
	for name_s in SIGNATURES:
		if name_s in implemented:
			have.append(name_s)
		else:
			missing.append(name_s)
	return {"implemented": have, "missing": missing,
		"percent": round(float(have.size()) / float(SIGNATURES.size()) * 100.0)}
