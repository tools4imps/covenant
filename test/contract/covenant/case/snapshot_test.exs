defmodule Covenant.SnapshotTest do
  use Covenant.Case, component: "covenant.case", async: false

  @moduletag :tmp_dir
  @moduletag obligation: ["covenant.case.I1", "covenant.case.I3"]

  setup %{tmp_dir: dir} do
    %{contracts: Covenant.ContractBuilder.copy_fixture_contracts(dir)}
  end

  defp compile(dir, name, id, sibling \\ Covenant.sibling_dir()) do
    Code.compile_string("""
    defmodule #{inspect(name)} do
      use Covenant.Case, component: "example.counter", contracts: #{inspect(dir)},
        sibling: #{inspect(sibling)}, register: false
      @tag obligation: "example.counter.#{id}"
      test "proof", do: :ok
    end
    """)
  end

  test "compiler processes share a snapshot and still check each obligation", %{contracts: dir} do
    :ok = Covenant.Case.preload!(contracts: dir)
    File.rm!(Path.join(dir, "example/counter.intent.md"))

    for mod <- [First, Second] do
      assert [{^mod, _}] = Task.async(fn -> compile(dir, mod, "I1") end) |> Task.await()
    end

    assert_raise CompileError, ~r/unknown obligation/, fn -> compile(dir, Unknown, "I99") end
    assert_raise CompileError, ~r/retired/, fn -> compile(dir, Retired, "I5") end
    assert_raise CompileError, fn -> compile(dir, OtherSibling, "I1", Path.join(dir, "other")) end
    assert_raise CompileError, fn -> compile(Path.join(dir, "missing"), OtherDir, "I1") end
  end

  test "reload sees edits and a failed reload leaves no previous proof", %{contracts: dir} do
    :ok = Covenant.Case.preload!(contracts: dir)
    path = Path.join(dir, "example/counter.intent.md")

    File.write!(
      path,
      String.replace(File.read!(path), "example.counter.I1", "example.counter.I9")
    )

    :ok = Covenant.Case.preload!(contracts: dir)
    assert_raise CompileError, ~r/unknown obligation/, fn -> compile(dir, Old, "I1") end
    assert [{New, _}] = compile(dir, New, "I9")
    File.write!(path, "invalid")
    assert_raise Covenant.ContractError, fn -> Covenant.Case.preload!(contracts: dir) end
    assert_raise CompileError, fn -> compile(dir, Invalid, "I9") end
  end
end
