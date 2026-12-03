set(testsuffix "CInterfaceRIF::")
set(testname "${testsuffix}prefixes")
add_executable(CInterfaceRIF_test_prefixes
	test_prefixes.c
)

target_link_libraries(CInterfaceRIF_test_prefixes
	CInterfaceRIF
)

add_test(NAME "${testname}" COMMAND CInterfaceRIF_test_prefixes
	ARGS
)
set_property(TEST ${testname} PROPERTY LABELS "CInterfaceRIF")
