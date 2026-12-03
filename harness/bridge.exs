# The harness bridge: the one piece between the reference embedder's
# GraphQL endpoint and the page that draws with the official A2UI React
# renderer. Development only; nothing here is part of the package.
#
#     mix run harness/bridge.exs
#
# It serves `harness/index.html` and the bundle `npm run build` writes to
# `harness/dist/`, and two JSON routes the page calls:
#
#   * `POST /bridge/start` - starts a Journey of the Path `RA2_PATH` names
#     (default `patron_registration`) over GraphQL, under the patron scope
#     of the session the bridge holds, and answers the A2UI messages
#     `RiddlerA2UI.surface/2` writes for the screen.
#   * `POST /bridge/action` - takes the renderer's action payload, sends it
#     as `submitJourney`, and answers the messages for what came back: an
#     `updateDataModel` of findings (`RiddlerA2UI.findings_update/3`), or a
#     `deleteSurface` of the old surface and a `createSurface` of the next.
#
# Every GraphQL call names `riddler.screens/1` and `riddler.screens/2` in
# `supports`, so a `group` and a `row` reach the adapter as containers.
#
# Environment: `RA2_PORT` (default 8790) is where the bridge listens and
# `RA2_ENDPOINT` (default http://127.0.0.1:8645/api/graphql) is the
# embedder's endpoint. The bridge logs a route and a status per request and
# never a request or response body: an action carries what was typed into
# an obscured field.

defmodule RiddlerA2UI.Harness.Bridge do
  @moduledoc false

  @supports ["riddler.screens/1", "riddler.screens/2"]

  @answer """
  fragment Answer on JourneyAnswer {
    __typename
    ... on JourneyScreen {
      screen { key title }
      elements
      moves { outcomes back }
      progress { step of }
    }
    ... on JourneyWaiting { reason retryAfterMs }
    ... on JourneyDone { result }
  }
  """

  @start """
  mutation Start($path: ID!, $kind: String!, $id: String!, $supports: [String!]) {
    startJourney(path: $path, scope: {kind: $kind, id: $id}, supports: $supports) {
      journey
      answer { ...Answer }
      findings { code message elementKey authorMessage }
    }
  }
  #{@answer}
  """

  @submit """
  mutation Submit($journey: ID!, $screen: String!, $outcome: String!,
                  $responses: RiddlerJSON!, $supports: [String!]) {
    submitJourney(journey: $journey, screen: $screen, outcome: $outcome,
                  responses: $responses, supports: $supports) {
      journey
      answer { ...Answer }
      findings { code message elementKey authorMessage }
    }
  }
  #{@answer}
  """

  def main do
    # Mix prunes the code path to the project's applications; the HTTP
    # client and what it calls are put back for this script alone.
    Enum.each([:inets, :public_key, :ssl], &Mix.ensure_application!/1)
    {:ok, _apps} = Application.ensure_all_started([:inets, :ssl])
    port = "RA2_PORT" |> System.get_env("8790") |> String.to_integer()
    endpoint = System.get_env("RA2_ENDPOINT", "http://127.0.0.1:8645/api/graphql")
    path = System.get_env("RA2_PATH", "patron_registration")

    {:ok, state} =
      Agent.start_link(fn ->
        %{endpoint: endpoint, path: path, cookie: nil, journey: nil, answer: nil, count: 0}
      end)

    {:ok, listen} =
      :gen_tcp.listen(port, [
        :binary,
        packet: :raw,
        active: false,
        reuseaddr: true,
        ip: {127, 0, 0, 1}
      ])

    IO.puts("bridge listening on http://127.0.0.1:#{port}/ for #{endpoint}")
    accept(listen, state)
  end

  defp accept(listen, state) do
    {:ok, socket} = :gen_tcp.accept(listen)
    serve(socket, state)
    accept(listen, state)
  end

  # One request per connection, answered and closed.
  defp serve(socket, state) do
    with {:ok, method, target, body} <- read_request(socket) do
      # A failure answers 500 with the exception's module only: its message
      # may quote a variable, and an action's variables carry what was typed.
      {status, type, payload} =
        try do
          route(method, target, body, state)
        rescue
          exception ->
            IO.puts("bridge failed: #{inspect(exception.__struct__)} at #{where(__STACKTRACE__)}")
            {500, "text/plain", "bridge failed: " <> inspect(exception.__struct__)}
        end

      IO.puts("#{method} #{target} #{status}")
      reply(socket, status, type, payload)
    end

    :gen_tcp.close(socket)
  end

  # The frames by module, function and arity only, never their arguments.
  defp where(stacktrace) do
    Enum.map_join(stacktrace, " < ", fn
      {module, function, arity, _location} when is_integer(arity) ->
        "#{inspect(module)}.#{function}/#{arity}"

      {module, function, args, _location} when is_list(args) ->
        "#{inspect(module)}.#{function}/#{length(args)}"

      _other ->
        "?"
    end)
  end

  defp read_request(socket, buffer \\ "") do
    case :binary.split(buffer, "\r\n\r\n") do
      [head, rest] ->
        [request_line | header_lines] = String.split(head, "\r\n")
        [method, target | _version] = String.split(request_line, " ")

        length = Enum.find_value(header_lines, 0, &content_length/1)
        read_body(socket, method, target, rest, length)

      [_partial] ->
        case :gen_tcp.recv(socket, 0, 10_000) do
          {:ok, data} -> read_request(socket, buffer <> data)
          error -> error
        end
    end
  end

  defp content_length(line) do
    case String.split(line, ":", parts: 2) do
      [name, value] ->
        if String.downcase(name) == "content-length",
          do: value |> String.trim() |> String.to_integer()

      _other ->
        nil
    end
  end

  defp read_body(_socket, method, target, body, length) when byte_size(body) >= length,
    do: {:ok, method, target, body}

  defp read_body(socket, method, target, body, length) do
    case :gen_tcp.recv(socket, 0, 10_000) do
      {:ok, data} -> read_body(socket, method, target, body <> data, length)
      error -> error
    end
  end

  defp reply(socket, status, type, payload) do
    head =
      "HTTP/1.1 #{status} #{reason(status)}\r\n" <>
        "content-type: #{type}\r\ncontent-length: #{byte_size(payload)}\r\n" <>
        "cache-control: no-store\r\nconnection: close\r\n\r\n"

    :gen_tcp.send(socket, head <> payload)
  end

  defp reason(200), do: "OK"
  defp reason(404), do: "Not Found"
  defp reason(_status), do: "Error"

  defp route("GET", "/", _body, _state), do: file("index.html", "text/html; charset=utf-8")
  defp route("GET", "/main.js", _body, _state), do: file("dist/main.js", "text/javascript")

  defp route("GET", "/main.js.map", _body, _state),
    do: file("dist/main.js.map", "application/json")

  defp route("POST", "/bridge/start", _body, state), do: json(start(state))
  defp route("POST", "/bridge/action", body, state), do: json(action(JSON.decode!(body), state))
  defp route(_method, _target, _body, _state), do: {404, "text/plain", "not found"}

  defp file(name, type) do
    case File.read(Path.join(__DIR__, name)) do
      {:ok, content} -> {200, type, content}
      {:error, _reason} -> {404, "text/plain", "not built: " <> name}
    end
  end

  defp json(value), do: {200, "application/json", JSON.encode!(value)}

  # The session cookie the endpoint sets names the visitor, and a patron
  # registration runs under the patron scope of that visitor. The cookie is
  # signed, not encrypted, so its payload reads as the term it carries.
  defp start(state) do
    %{endpoint: endpoint, path: path} = Agent.get(state, & &1)
    {_data, cookie} = graphql(endpoint, nil, "query Ping { __typename }", %{})
    visitor = visitor(cookie)

    {data, _cookie} =
      graphql(endpoint, cookie, @start, %{
        "path" => path,
        "kind" => "patron",
        "id" => visitor,
        "supports" => @supports
      })

    %{"startJourney" => payload} = data
    # A new page has a new renderer: no surface of an earlier start is on it,
    # so nothing is deleted. The count runs on, so no surface id repeats.
    Agent.update(state, &%{&1 | cookie: cookie, journey: payload["journey"], answer: nil})
    answered(payload, state)
  end

  defp action(%{"context" => context}, state) do
    %{endpoint: endpoint, cookie: cookie, journey: journey, answer: answer} =
      Agent.get(state, & &1)

    responses = single_choices(context["responses"] || %{}, answer)

    {data, _cookie} =
      graphql(endpoint, cookie, @submit, %{
        "journey" => journey,
        "screen" => context["screen"],
        "outcome" => context["outcome"],
        "responses" => responses,
        "supports" => @supports
      })

    answered(data["submitJourney"], state)
  end

  # A submit the screen refused: its findings, written for the surface on
  # screen. Anything else: the old surface deleted and the next created.
  defp answered(%{"findings" => [_first | _rest] = findings}, state) do
    %{answer: answer, count: count} = Agent.get(state, & &1)
    findings = Enum.map(findings, &finding/1)

    {:ok, update} =
      RiddlerA2UI.findings_update(answer, findings, surface_id: surface_id(answer, count))

    %{"state" => "findings", "messages" => [update.message], "unmapped" => update.unmapped}
  end

  defp answered(%{"answer" => graphql_answer}, state) do
    %{answer: previous, count: count} = Agent.get(state, & &1)
    answer = presented(graphql_answer)

    delete =
      case previous do
        nil ->
          []

        previous ->
          [
            %{
              "version" => RiddlerA2UI.a2ui_version(),
              "deleteSurface" => %{"surfaceId" => surface_id(previous, count)}
            }
          ]
      end

    Agent.update(state, &%{&1 | answer: answer, count: count + 1})

    case RiddlerA2UI.surface(answer, surface_id: surface_id(answer, count + 1)) do
      {:ok, surface} ->
        %{
          "state" => "screen",
          "screen" => answer["screen"]["key"],
          "messages" => delete ++ [surface.message],
          "unmapped" => surface.unmapped,
          "moves" => answer["moves"],
          "progress" => answer["progress"]
        }

      {:error, :not_a_screen} ->
        %{"state" => answer["state"], "messages" => delete, "unmapped" => [], "answer" => answer}
    end
  end

  defp surface_id(%{"screen" => %{"key" => key}}, count), do: "#{key}-#{count}"
  defp surface_id(_answer, count), do: "surface-#{count}"

  # The GraphQL answer read back into the shape `Riddler.Journey.present/3`
  # answers, which is what the adapter takes.
  defp presented(%{"__typename" => "JourneyScreen"} = screen) do
    info = screen["screen"]

    %{
      "state" => "screen",
      "screen" =>
        %{"key" => info["key"], "elements" => screen["elements"]}
        |> put_present("title", info["title"]),
      "moves" => screen["moves"]
    }
    |> put_present("progress", screen["progress"])
  end

  defp presented(%{"__typename" => "JourneyWaiting"} = waiting),
    do: %{"state" => "waiting", "reason" => waiting["reason"]}

  defp presented(%{"__typename" => "JourneyDone"} = done),
    do: %{"state" => "done", "result" => done["result"]}

  defp put_present(map, _key, nil), do: map
  defp put_present(map, key, value), do: Map.put(map, key, value)

  defp finding(finding) do
    %{
      "code" => finding["code"],
      "message" => finding["message"],
      "element_key" => finding["elementKey"],
      "author_message" => finding["authorMessage"]
    }
  end

  # A single choice is drawn as a picker whose value is a list; riddler
  # reads one string.
  defp single_choices(responses, answer) do
    keys = single_choice_keys(get_in(answer, ["screen", "elements"]) || [])

    Map.new(responses, fn
      {key, [value]} when is_binary(value) ->
        if key in keys, do: {key, value}, else: {key, [value]}

      pair ->
        pair
    end)
  end

  defp single_choice_keys(elements) do
    Enum.flat_map(elements, fn
      %{"type" => "choice_question", "key" => key} = element ->
        if element["select"] == "many", do: [], else: [key]

      %{"elements" => children} when is_list(children) ->
        single_choice_keys(children)

      _other ->
        []
    end)
  end

  defp graphql(endpoint, cookie, query, variables) do
    body = JSON.encode!(%{"query" => query, "variables" => variables})
    headers = if cookie, do: [{~c"cookie", String.to_charlist(cookie)}], else: []

    {:ok, {{_version, 200, _reason}, response_headers, response}} =
      :httpc.request(
        :post,
        {String.to_charlist(endpoint), headers, ~c"application/json", body},
        [timeout: 30_000],
        body_format: :binary
      )

    cookie =
      Enum.find_value(response_headers, cookie, fn {name, value} ->
        if name == ~c"set-cookie", do: value |> to_string() |> String.split(";") |> hd()
      end)

    case JSON.decode!(response) do
      %{"data" => data} when is_map(data) -> {data, cookie}
      other -> raise "GraphQL answered no data: #{inspect(Map.keys(other))}"
    end
  end

  defp visitor(cookie) do
    [_name, value] = String.split(cookie, "=", parts: 2)
    [_algorithm, payload, _signature] = String.split(value, ".")
    term = payload |> Base.url_decode64!(padding: false) |> :erlang.binary_to_term([:safe])
    find_visitor(term)
  end

  defp find_visitor(%{"visitor" => visitor}) when is_binary(visitor), do: visitor

  defp find_visitor(term) when is_tuple(term),
    do: term |> Tuple.to_list() |> Enum.find_value(&find_visitor/1)

  defp find_visitor(_term), do: nil
end

RiddlerA2UI.Harness.Bridge.main()
