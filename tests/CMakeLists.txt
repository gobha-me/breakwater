include(FetchContent)

FetchContent_Declare(
    Catch2
    GIT_REPOSITORY https://github.com/catchorg/Catch2.git
    GIT_TAG v3.16.0
    GIT_SHALLOW TRUE
    SYSTEM
)
FetchContent_MakeAvailable(Catch2)

add_executable(breakwater_tests test_s3_mutations.cpp test_rng.cpp test_board.cpp test_mission.cpp test_intents.cpp test_turn.cpp test_outcome.cpp test_log.cpp test_soak.cpp test_solver.cpp test_campaign.cpp test_s3_contracts.cpp)
target_link_libraries(breakwater_tests PRIVATE breakwater::core breakwater_warnings Catch2::Catch2WithMain)
target_compile_definitions(breakwater_tests PRIVATE BREAKWATER_LOG_DIR="${CMAKE_CURRENT_SOURCE_DIR}/logs")

list(APPEND CMAKE_MODULE_PATH ${catch2_SOURCE_DIR}/extras)
include(Catch)
catch_discover_tests(breakwater_tests)

# Independent behavior contracts. Expected base defects remain strict in the
# Godot script; only their completed assertion verdict is classified as XFAIL.
option(BREAKWATER_S3_EXPECT_BASE_FAILURES "Report known S3 base defects as expected failures" ON)
find_package(Python3 REQUIRED COMPONENTS Interpreter)
file(READ "${CMAKE_CURRENT_SOURCE_DIR}/s3/cases.json" _s3_cases)
string(JSON _s3_count LENGTH "${_s3_cases}")
math(EXPR _s3_last "${_s3_count} - 1")
find_program(_s3_godot NAMES godot)
if(BREAKWATER_BUILD_EXTENSION AND _s3_godot)
add_test(NAME s3.import COMMAND "${Python3_EXECUTABLE}" "${CMAKE_CURRENT_SOURCE_DIR}/s3/import_project.py")
set_tests_properties(s3.import PROPERTIES FIXTURES_SETUP s3_resources LABELS "s3;infrastructure"
                     RUN_SERIAL TRUE TIMEOUT 180)
foreach(_index RANGE ${_s3_last})
    string(JSON _case MEMBER "${_s3_cases}" ${_index})
    string(JSON _xfail GET "${_s3_cases}" ${_case} xfail)
    set(_expected)
    set(_labels "s3;behavior")
    if(_xfail)
        list(APPEND _labels "expected-failing-on-base")
        if(BREAKWATER_S3_EXPECT_BASE_FAILURES)
            set(_expected --expect-base-failure)
        endif()
    endif()
    add_test(NAME s3.${_case} COMMAND "${Python3_EXECUTABLE}" "${CMAKE_CURRENT_SOURCE_DIR}/s3/run.py"
             --case ${_case} ${_expected})
    set_tests_properties(s3.${_case} PROPERTIES LABELS "${_labels}" SKIP_RETURN_CODE 77 TIMEOUT 125
                         RUN_SERIAL TRUE FIXTURES_REQUIRED s3_resources)
endforeach()
endif()

foreach(_case download_failure bad_checksum missing_checksum bad_archive configure_failure build_failure
              export_failure missing_godot unknown_argument missing_artifact empty_artifact crashed_check script_error_check)
    set(_expected)
    set(_labels "s3;export")
    if(_case MATCHES "^(unknown_argument|missing_artifact|empty_artifact|crashed_check|script_error_check)$")
        list(APPEND _labels "expected-failing-on-base")
        if(BREAKWATER_S3_EXPECT_BASE_FAILURES)
            set(_expected --expect-base-failure)
        endif()
    endif()
    add_test(NAME s3.export_${_case} COMMAND "${Python3_EXECUTABLE}"
             "${CMAKE_CURRENT_SOURCE_DIR}/s3/export_failures.py" --case ${_case} ${_expected})
    set_tests_properties(s3.export_${_case} PROPERTIES LABELS "${_labels}" SKIP_RETURN_CODE 77 TIMEOUT 20)
endforeach()

option(BREAKWATER_S3_REAL_EXPORT "Run the real desktop export and standalone replay integration" OFF)
if(BREAKWATER_S3_REAL_EXPORT)
    add_test(NAME s3.export_artifact COMMAND "${Python3_EXECUTABLE}"
             "${CMAKE_CURRENT_SOURCE_DIR}/s3/export_artifact.py")
    set_tests_properties(s3.export_artifact PROPERTIES LABELS "s3;export;integration"
                         RUN_SERIAL TRUE TIMEOUT 4200)
endif()

# bw_replay, end to end: a good log replays, a refused command and a malformed
# log each fail, with the reason on stderr.
if(BREAKWATER_BUILD_TOOLS)
    set(_logs ${CMAKE_CURRENT_SOURCE_DIR}/logs)
    add_test(NAME bw_replay.win COMMAND bw_replay ${_logs}/win-seed20.log)
    set_tests_properties(bw_replay.win PROPERTIES PASS_REGULAR_EXPRESSION "outcome won")
    foreach(_case refused malformed)
        add_test(NAME bw_replay.${_case}.fails COMMAND bw_replay ${_logs}/invalid/${_case}.log)
        set_tests_properties(bw_replay.${_case}.fails PROPERTIES WILL_FAIL TRUE)
    endforeach()
    add_test(NAME bw_replay.refused.reason COMMAND bw_replay ${_logs}/invalid/refused.log)
    set_tests_properties(bw_replay.refused.reason PROPERTIES PASS_REGULAR_EXPRESSION
                                                             "command 1 refused: destination is out of reach")
    add_test(NAME bw_replay.malformed.reason COMMAND bw_replay ${_logs}/invalid/malformed.log)
    set_tests_properties(bw_replay.malformed.reason PROPERTIES PASS_REGULAR_EXPRESSION
                                                               "malformed.log:4: 'shove' direction must be N, E, S or W")
endif()
