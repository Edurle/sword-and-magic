extends Node
## 按改动选测试用的追踪器(tools/test_map.py)。真的工程里没有这个自动加载——tools/test_map.py 往 ~/.cache 下拷一份工程,
## 给每个函数的开头插一句 `TestTrace.on[编号] = true`(编号对应"哪个文件的哪个函数"), 再把它注册成第一个自动加载。
## run_tests.gd 的 _run_test 每跑一个测试: begin() 清空, 跑完 dump() 打一行"TRACE 测试名 编号 编号 ..."——
## 这个测试进过哪些函数, tools/test_map.py 照它记下来, 以后改了哪些函数就只跑进过它们的测试。

## 这个测试进过的函数: 编号 -> true
var on: Dictionary = {}

func begin() -> void:
	on.clear()

func dump(name: String) -> void:
	var ids := on.keys()
	ids.sort()
	var parts := PackedStringArray()
	for id in ids:
		parts.append(str(id))
	print("TRACE\t%s\t%s" % [name, " ".join(parts)])
