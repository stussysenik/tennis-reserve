defmodule TennisReserve.BuildInfo do
  @moduledoc false

  @app :tennis_reserve
  @sha_env_vars ["VERCEL_GIT_COMMIT_SHA", "SOURCE_VERSION", "GITHUB_SHA"]

  def badge do
    %{number: "#{date_code()}.#{revision_code()}", detail: detail_text()}
  end

  defp detail_text do
    "Verze #{app_version()} · #{revision_source()}"
  end

  defp app_version do
    @app
    |> Application.spec(:vsn)
    |> to_string()
  end

  defp date_code do
    date = Date.utc_today()
    day_of_year = date |> Date.day_of_year() |> Integer.to_string() |> String.pad_leading(3, "0")
    "#{date.year}.#{day_of_year}"
  end

  defp revision_code do
    case build_number_from_env() do
      {:ok, number} ->
        number
        |> Integer.to_string()
        |> String.pad_leading(4, "0")

      :error ->
        commit_sha_from_env()
        |> sha_revision_code()
    end
  end

  defp revision_source do
    case build_number_from_env() do
      {:ok, number} ->
        "CI build ##{number}"

      :error ->
        case commit_sha_from_env() do
          nil -> "lokální build"
          sha -> "commit #{String.slice(sha, 0, 7)}"
        end
    end
  end

  defp build_number_from_env do
    case System.get_env("BUILD_NUMBER") do
      nil ->
        :error

      value ->
        case Integer.parse(value) do
          {number, ""} when number >= 0 -> {:ok, number}
          _ -> :error
        end
    end
  end

  defp commit_sha_from_env do
    Enum.find_value(@sha_env_vars, fn var ->
      case System.get_env(var) do
        nil ->
          nil

        value ->
          trimmed = String.trim(value)
          if trimmed == "", do: nil, else: trimmed
      end
    end)
  end

  defp sha_revision_code(nil), do: "0000"

  defp sha_revision_code(sha) do
    hex =
      sha
      |> String.downcase()
      |> String.replace(~r/[^0-9a-f]/, "")
      |> String.slice(0, 6)

    case Integer.parse(hex || "", 16) do
      {number, ""} ->
        number
        |> rem(10_000)
        |> Integer.to_string()
        |> String.pad_leading(4, "0")

      _ ->
        "0000"
    end
  end
end
