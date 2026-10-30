#include "breakwater/log.hpp"
#include "breakwater/mission.hpp"
#include "breakwater/rng.hpp"
#include "breakwater/seeds.hpp"
#include "breakwater/solver.hpp"

#include <catch2/catch_test_macros.hpp>

#include <cstddef>
#include <cstdint>
#include <cstring>
#include <format>
#include <fstream>
#include <memory>
#include <sstream>
#include <string>
#include <variant>
#include <vector>

#if defined(__linux__)
#include <sys/mman.h>
#include <unistd.h>
#endif

using namespace breakwater;

namespace {

Board dry_island() {
    Board board;
    for (std::size_t i = 0; i < kTileCount; ++i) {
        board.set_tile(tile_coord(i), Tile{.elevation = 8});
    }
    board.advance_tide();
    return board;
}

std::string read_fixture(const std::string& name) {
    std::ifstream file{std::string{BREAKWATER_LOG_DIR} + "/" + name};
    REQUIRE(file);
    std::stringstream contents;
    contents << file.rdbuf();
    return contents.str();
}

} // namespace

TEST_CASE("S3 bounded RNG rejects zero but accepts the exact rejection threshold", "[s3][mutation][rng]") {
    // Inverting the specified SplitMix64 permutation gives first draws 0
    // and 1. With bound 3, the rejection threshold is exactly 1. Ordinary
    // sampling almost never reaches either boundary on a 64-bit generator.
    Rng rejected{0x61C8864680B583EBULL};
    CHECK(rejected.below(3) == 1U);
    CHECK(rejected.next() == 0x6E789E6AA1B965F4ULL);

    Rng accepted{0xF8364607E9C949BDULL};
    CHECK(accepted.below(3) == 1U);
    CHECK(accepted.next() == 0xFFF81B27EE6EC5CFULL);
}

TEST_CASE("S3 offered seed boundaries are enforced at runtime and wrap to the first seed", "[s3][mutation][seeds]") {
    // Read runtime inputs so a constexpr/static_assert check cannot conceal
    // an IR mutant of the actual function called by the game.
    std::istringstream inputs{"999 1000 1001 18446744073709551615"};
    std::uint64_t last{};
    REQUIRE(inputs >> last);
    REQUIRE(is_offered(last));
    CHECK(next_offered(last) == 0);
    std::uint64_t outside{};
    int checked = 0;
    while (inputs >> outside) {
        CHECK_FALSE(is_offered(outside));
        ++checked;
    }
    CHECK(checked == 3);

    std::istringstream successors{"34 36\n35 36\n978 980\n998 999"};
    std::uint64_t from{};
    std::uint64_t expected{};
    checked = 0;
    while (successors >> from >> expected) {
        CAPTURE(from);
        CHECK(next_offered(from) == expected);
        ++checked;
    }
    CHECK(checked == 4);
}

TEST_CASE("S3 identical boards with different seed bytes retain distinct replay identities", "[s3][mutation][hash]") {
    const auto board = dry_island();
    const auto zero = Mission::from_board(0, board, {.intents = {}, .spawns = {}});
    for (unsigned byte = 0; byte < sizeof(std::uint64_t); ++byte) {
        CAPTURE(byte);
        const auto seed = std::uint64_t{1} << (8 * byte);
        const auto changed = Mission::from_board(seed, board, {.intents = {}, .spawns = {}});
        CHECK(changed.state_hash() != zero.state_hash());
    }
}

TEST_CASE("S3 committed mission logs retain every published state hash", "[s3][mutation][replay]") {
    for (const std::string name : {"win-seed20", "loss-town-seed19", "loss-engineers-seed39"}) {
        CAPTURE(name);
        const auto log = parse_log(read_fixture(name + ".log"));
        REQUIRE(log);
        Mission mission = Mission::generate(log->seed);
        std::istringstream hashes{read_fixture(name + ".hashes")};
        const auto check_hash = [&mission, &hashes](const std::string& prefix) {
            std::string line;
            REQUIRE(std::getline(hashes, line));
            CHECK(line == prefix + std::format("{:016x}", mission.state_hash()));
        };
        check_hash("start ");
        int turns = 0;
        for (const auto& command : log->commands) {
            REQUIRE(mission.apply(command));
            if (std::holds_alternative<EndTurnCommand>(command)) {
                check_hash(std::format("end {} ", ++turns));
            }
        }
        std::string outcome;
        REQUIRE(std::getline(hashes, outcome));
        REQUIRE(mission.outcome() != Outcome::InProgress);
        CHECK(outcome == (mission.outcome() == Outcome::Won ? "outcome won" : "outcome lost"));
        std::string trailing;
        CHECK_FALSE(std::getline(hashes, trailing));
    }
}

TEST_CASE("S3 engineer IDs at the exact end of storage are rejected without changing state",
          "[s3][mutation][rejection]") {
    for (auto mission : {Mission::generate(20), Mission::from_board(0, dry_island(), {.intents = {}, .spawns = {}})}) {
        const auto id = mission.board().unit_count();
        const auto before = mission.state_hash();
        CHECK(mission.reachable(id).empty());
        for (const Command& command : std::vector<Command>{MoveCommand{.engineer = id, .to = {0, 0}},
                                                           ShoveCommand{.engineer = id, .dir = Direction::North},
                                                           PullCommand{.engineer = id, .dir = Direction::South}}) {
            const auto result = mission.apply(command);
            REQUIRE_FALSE(result);
            CHECK(result.error() == Rejection::NotAnEngineer);
            CHECK(mission.state_hash() == before);
            CHECK(mission.take_events().empty());
        }
    }
}

TEST_CASE("S3 a preview excludes pending playback without consuming it", "[s3][mutation][preview]") {
    Board board = dry_island();
    const auto engineer = board.add_unit(UnitKind::Engineer, {3, 3}, 2);
    const auto victim = board.add_unit(UnitKind::Crawler, {3, 1}, 2);
    auto mission = Mission::from_board(0, board, {.intents = {}, .spawns = {}});
    REQUIRE(mission.apply(MoveCommand{.engineer = engineer, .to = {3, 2}}));
    const auto before = mission.state_hash();
    auto preview = mission.preview(ShoveCommand{.engineer = engineer, .dir = Direction::North});
    REQUIRE(preview);
    CHECK(preview->take_events() ==
          std::vector<Event>{{.kind = EventKind::UnitShoved, .unit = victim, .from = {3, 1}, .to = {3, 0}}});
    CHECK(preview->board().unit(victim).pos == Coord{3, 0});
    CHECK(mission.state_hash() == before);
    CHECK(mission.board().unit(victim).pos == Coord{3, 1});
    CHECK(mission.action_state(engineer) == ActionState::Moved);
    CHECK(mission.take_events() ==
          std::vector<Event>{{.kind = EventKind::UnitMoved, .unit = engineer, .from = {3, 3}, .to = {3, 2}}});
}

TEST_CASE("S3 a pull that razes the last required cottage ends the mission immediately", "[s3][mutation][pull]") {
    Board board = dry_island();
    board.set_tile({3, 4}, Tile{.elevation = 8, .building_hp = 1});
    const auto engineer = board.add_unit(UnitKind::Engineer, {3, 3}, 2);
    (void)board.add_unit(UnitKind::Crawler, {3, 5}, 2);
    auto mission = Mission::from_board(0, board, {.intents = {}, .spawns = {}});
    const Command command = PullCommand{.engineer = engineer, .dir = Direction::South};
    const auto preview = mission.preview(command);
    REQUIRE(preview);
    CHECK(preview->outcome() == Outcome::Lost);
    CHECK(mission.outcome() == Outcome::InProgress);
    REQUIRE(mission.apply(command));
    CHECK(mission.outcome() == Outcome::Lost);
    CHECK(mission.razed() == 1);
    CHECK(mission.board().tile({3, 4}).building_hp == 0);
    CHECK(mission.state_hash() == preview->state_hash());
    const auto events = mission.take_events();
    REQUIRE(events.size() == 4);
    CHECK(events.back().kind == EventKind::MissionEnded);
    const auto before = mission.state_hash();
    const auto refused = mission.apply(EndTurnCommand{});
    REQUIRE_FALSE(refused);
    CHECK(refused.error() == Rejection::MissionOver);
    CHECK(mission.state_hash() == before);
    CHECK(mission.take_events().empty());
}

TEST_CASE("S3 solver backtracking returns a replayable winning certificate", "[s3][mutation][solver]") {
    const auto start = Mission::generate(20);
    const auto result = solve(start, {.node_budget = kProofBudget, .allow_shove = true});
    REQUIRE(result.verdict == Verdict::Winnable);
    REQUIRE_FALSE(result.witness.empty());
    CHECK(result.nodes <= kProofBudget);
    // This real offered seed explores rejected branches before finding a
    // winning line. Stale commands from those branches must not leak into it.
    REQUIRE(result.nodes > result.witness.size());
    Mission replay = start;
    for (const auto& command : result.witness) {
        REQUIRE(replay.apply(command));
    }
    CHECK(replay.outcome() == Outcome::Won);
}

TEST_CASE("S3 replay parsing accepts long whitespace at every record boundary", "[s3][mutation][log]") {
    const std::string padding(128, ' ');
    const std::string text = padding + "breakwater-log 1" + padding + "\n" + padding + "seed 20" + padding + "\n" +
                             padding + "end" + padding;
    const auto parsed = parse_log(text);
    REQUIRE(parsed);
    CHECK(parsed->seed == 20);
    REQUIRE(parsed->commands.size() == 1);
    CHECK(std::holds_alternative<EndTurnCommand>(parsed->commands.front()));
}

#if defined(__linux__)
TEST_CASE("S3 replay parsing respects a view ending at an unreadable page", "[s3][mutation][log][boundary]") {
    const auto page_size = sysconf(_SC_PAGESIZE);
    REQUIRE(page_size > 0);
    const auto page = static_cast<std::size_t>(page_size);
    const auto bytes = page * 2;
    void* const mapped = mmap(nullptr, bytes, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    REQUIRE(mapped != MAP_FAILED);
    const auto unmap = [bytes](void* address) { (void)munmap(address, bytes); };
    const std::unique_ptr<void, decltype(unmap)> storage{mapped, unmap};
    auto* const guard = static_cast<char*>(storage.get()) + page;
    REQUIRE(mprotect(guard, page, PROT_NONE) == 0);
    // No terminator is required by string_view. A read past its trailing
    // whitespace reaches the guard, rather than accidentally readable memory.
    constexpr std::string_view input = "breakwater-log 1\nseed 20\nend   ";
    REQUIRE(input.size() < page);
    char* const start = guard - input.size();
    std::memcpy(start, input.data(), input.size());
    const auto parsed = parse_log(std::string_view{start, input.size()});
    REQUIRE(parsed);
    CHECK(parsed->seed == 20);
    REQUIRE(parsed->commands.size() == 1);
    CHECK(std::holds_alternative<EndTurnCommand>(parsed->commands.front()));
}
#endif
