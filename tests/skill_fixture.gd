extends RefCounted
## 第七、八行最右两列现在有星图师的四招。只有使用这四格的独立探针换掉它们。
static func with_probe_space() -> Dictionary:
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	table.skills = table.skills.filter(func(row: Dictionary) -> bool:
		return row.pos[0] < 3 or row.pos[1] < 6)
	return table
