#include "breakwater/mission.hpp"

#include <catch2/catch_test_macros.hpp>

#include <algorithm>
#include <cstdint>
#include <vector>

using namespace breakwater;

namespace {

Board raised_board() {
    Board board;
    for (std::size_t i = 0; i < kTileCount; ++i) {
        board.set_tile(tile_coord(i), Tile{.elevation = 8});
    }
    board.advance_tide();
    return board;
}

bool has(const std::vector<Coord>& tiles, Coord tile) { return std::ranges::find(tiles, tile) != tiles.end(); }

} // namespace

TEST_CASE("S3 raised terrain and the central column boundary do not change legal movement", "[s3][reach]") {
    for (int x = 0; x < kBoardSize - 1; ++x) {
        for (const Direction dir : {Direction::East, Direction::West}) {
            Board board = raised_board();
            const Coord from{dir == Direction::East ? x : x + 1, 4};
            const Coord to = step(from, dir);
            board.set_tile(to, Tile{.elevation = 3});
            const auto engineer = board.add_unit(UnitKind::Engineer, from, 2);
            auto mission = Mission::from_board(20, board, {.intents = {}, .spawns = {}});
            INFO("boundary " << x << '/' << x + 1);
            REQUIRE(has(mission.reachable(engineer), to));
            REQUIRE(mission.apply(MoveCommand{.engineer = engineer, .to = to}));
            CHECK(mission.board().unit(engineer).pos == to);
            CHECK(mission.action_state(engineer) == ActionState::Moved);
            CHECK(mission.take_events() ==
                  std::vector<Event>{{.kind = EventKind::UnitMoved, .unit = engineer, .from = from, .to = to}});
        }
    }
}

TEST_CASE("S3 a blocked shove publishes stationary shove and collision damage in order", "[s3][feedback]") {
    for (const auto obstacle :
         {PushOutcome::BlockedByEdge, PushOutcome::BlockedByBuilding, PushOutcome::BlockedByUnit}) {
        Board board = raised_board();
        const Coord at = obstacle == PushOutcome::BlockedByEdge ? Coord{3, 0} : Coord{3, 3};
        const Coord blocker = step(at, Direction::North);
        const auto engineer = board.add_unit(UnitKind::Engineer, step(at, Direction::South), 2);
        const auto victim = board.add_unit(UnitKind::Crawler, at, 2);
        UnitId other = 0;
        if (obstacle == PushOutcome::BlockedByBuilding) {
            board.set_tile(blocker, Tile{.elevation = 8, .building_hp = 2});
        } else if (obstacle == PushOutcome::BlockedByUnit) {
            other = board.add_unit(UnitKind::Crawler, blocker, 2);
        }
        auto mission = Mission::from_board(20, board, {.intents = {}, .spawns = {}});
        const ShoveCommand command{.engineer = engineer, .dir = Direction::North};
        const auto original = mission.state_hash();
        auto preview = mission.preview(command);
        REQUIRE(preview.has_value());
        CHECK(mission.state_hash() == original);
        CHECK(mission.take_events().empty());
        REQUIRE(mission.apply(command));
        const auto events = mission.take_events();
        REQUIRE(events.size() == (obstacle == PushOutcome::BlockedByEdge ? 2 : 3));
        CHECK(events[0] == Event{.kind = EventKind::UnitShoved, .unit = victim, .from = at, .to = at});
        CHECK(events[1] == Event{.kind = EventKind::UnitDamaged, .unit = victim, .from = at, .to = at, .value = 1});
        CHECK(events == preview->take_events());
        CHECK(mission.state_hash() == preview->state_hash());
        CHECK(mission.state_hash() != original);
        CHECK(mission.action_state(engineer) == ActionState::Done);
        CHECK(mission.board().unit(victim).hp == 1);
        CHECK(mission.board().unit(victim).pos == at);
        if (obstacle == PushOutcome::BlockedByBuilding) {
            CHECK(events[2] ==
                  Event{.kind = EventKind::BuildingDamaged, .unit = victim, .from = at, .to = blocker, .value = 1});
        } else if (obstacle == PushOutcome::BlockedByUnit) {
            CHECK(events[2] ==
                  Event{.kind = EventKind::UnitDamaged, .unit = other, .from = blocker, .to = blocker, .value = 1});
        }
    }
}

TEST_CASE("S3 flooding compares elevation strictly against tide on both sides of a column boundary", "[s3][tide]") {
    for (int tide = 0; tide <= 9; ++tide) {
        Board board;
        for (int i = 0; i < tide; ++i) {
            board.advance_tide();
        }
        for (int elevation = 0; elevation <= 8; ++elevation) {
            for (const int x : {3, 4}) {
                board.set_tile({x, 4}, Tile{.elevation = static_cast<std::uint8_t>(elevation)});
                CHECK(board.flooded({x, 4}) == (elevation < tide));
            }
        }
    }
}
