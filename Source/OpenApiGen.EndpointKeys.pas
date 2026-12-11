unit OpenApiGen.EndpointKeys;

(* Cles d'endpoint (decisions D13 et D37).

  Cle d'endpoint : "METHODE chemin", methode en majuscules, noms de parametres tels que dans le swagger,
  sans "/" final (pour la cle seulement : le chemin emis reste brut).
  Cle logique : la cle sans le segment /api/<v1|v2|v3|latest>, chaque {x} reduit a {}. *)

interface

function EndpointKey(const HttpMethod, Path: string): string;

/// <summary>Normalise une cle saisie (casse de la methode, espaces, "/" final).
/// Retourne False si elle n'a pas la forme "METHODE /chemin".</summary>
function TryNormalizeKey(const Key: string; out Normalized: string): Boolean;

function LogicalKey(const Key: string): string;

/// <summary>Segment de version de la cle (v1, v2, v3, latest, en minuscules), vide sans segment /api/&lt;version&gt;.
/// Deux cles de meme cle logique et de meme version ne different que par le nom de leurs parametres.</summary>
function KeyVersion(const Key: string): string;

implementation

uses
  System.SysUtils;

function TrimTrailingSlash(const Path: string): string;
begin
  Result := Path;
  while (Length(Result) > 1) and (Result[Length(Result)] = '/') do
    SetLength(Result, Length(Result) - 1);
end;

function EndpointKey(const HttpMethod, Path: string): string;
begin
  Result := UpperCase(HttpMethod) + ' ' + TrimTrailingSlash(Path);
end;

function TryNormalizeKey(const Key: string; out Normalized: string): Boolean;
var
  Trimmed, Method, Path: string;
  P: Integer;
begin
  Normalized := '';
  Trimmed := Key.Trim;
  P := Pos(' ', Trimmed);
  if P <= 1 then
    Exit(False);
  Method := Copy(Trimmed, 1, P - 1);
  Path := Copy(Trimmed, P + 1).Trim;
  Result := Path.StartsWith('/');
  if Result then
    Normalized := EndpointKey(Method, Path);
end;

function LogicalKey(const Key: string): string;
var
  P: Integer;
  Method, Path, Version: string;
  I, Depth: Integer;
  Builder: TStringBuilder;
begin
  P := Pos(' ', Key);
  if P = 0 then
    Exit(Key);
  Method := Copy(Key, 1, P - 1);
  Path := Copy(Key, P + 1);

  // Segment /api/<version>
  if Path.StartsWith('/api/') then
  begin
    Version := Copy(Path, 6, Pos('/', Path + '/', 6) - 6);
    if SameText(Version, 'v1') or SameText(Version, 'v2') or SameText(Version, 'v3') or SameText(Version, 'latest') then
      Path := Copy(Path, 6 + Length(Version));
    if Path = '' then
      Path := '/';
  end;

  // {x} -> {}
  Builder := TStringBuilder.Create;
  try
    Depth := 0;
    for I := 1 to Length(Path) do
      case Path[I] of
        '{':
          begin
            Builder.Append('{');
            Inc(Depth);
          end;
        '}':
          begin
            Builder.Append('}');
            if Depth > 0 then
              Dec(Depth);
          end;
      else
        if Depth = 0 then
          Builder.Append(Path[I]);
      end;
    Result := Method + ' ' + Builder.ToString;
  finally
    Builder.Free;
  end;
end;

function KeyVersion(const Key: string): string;
var
  P: Integer;
  Path: string;
begin
  Result := '';
  P := Pos(' ', Key);
  if P = 0 then
    Exit;
  Path := Copy(Key, P + 1);
  if not Path.StartsWith('/api/') then
    Exit;
  Result := LowerCase(Copy(Path, 6, Pos('/', Path + '/', 6) - 6));
  if (Result <> 'v1') and (Result <> 'v2') and (Result <> 'v3') and (Result <> 'latest') then
    Result := '';
end;

end.
