#!/usr/bin/env bash
# Creates and removes the AWS Amplify preview for a pull request.
#
#   amplify-preview.sh ensure <pr-number> <head-branch>
#   amplify-preview.sh remove <pr-number> <head-branch> [comment]
#   amplify-preview.sh sweep
#
# A preview is an Amplify branch named after the PR's head branch, building it
# on every push. Each one counts toward Amplify's 50-branches-per-app quota, so
# only PRs that are ready for review get one. `remove` also deletes the
# `pr-<number>` branch Amplify's native PR previews created. `sweep` brings
# every open PR in line: a preview for each ready PR, none for drafts.
#
# Needs AWS credentials for the github-documentation-amplify-previews role,
# GH_TOKEN with pull-requests: write, AMPLIFY_APP_ID and GITHUB_REPOSITORY.
set -euo pipefail

app="${AMPLIFY_APP_ID:?}"
repo="${GITHUB_REPOSITORY:?}"
marker="<!-- amplify-preview -->"

# Prints "yes" when the Amplify branch exists, "no" when it doesn't, and fails
# on any other error. Callers assign its output to a variable, so that failure
# stops the script under `set -e`.
branch_exists() {
  local err
  if err=$(aws amplify get-branch --app-id "$app" --branch-name "$1" 2>&1 >/dev/null); then
    echo yes
  elif [[ "$err" == *NotFoundException* ]]; then
    echo no
  else
    echo "$err" >&2
    return 1
  fi
}

delete_branch() {
  local exists
  exists=$(branch_exists "$1")
  if [[ "$exists" == yes ]]; then
    aws amplify delete-branch --app-id "$app" --branch-name "$1" >/dev/null
    echo "Deleted Amplify branch $1"
  fi
}

# Creates the PR's comment, or edits it in place when it already exists.
upsert_comment() {
  local pr="$1" body="$marker"$'\n'"$2" ids id
  ids=$(gh api --paginate "repos/$repo/issues/$pr/comments" \
    --jq ".[] | select(.user.login == \"github-actions[bot]\" and (.body | startswith(\"$marker\"))) | .id")
  id="${ids%%$'\n'*}"
  if [[ -n "$id" ]]; then
    gh api -X PATCH "repos/$repo/issues/comments/$id" -f body="$body" >/dev/null
  else
    gh api -X POST "repos/$repo/issues/$pr/comments" -f body="$body" >/dev/null
  fi
}

ensure() {
  local pr="$1" branch="$2" display domain job exists
  if [[ "$branch" == main ]]; then
    echo "PR #$pr builds from main, which is the production branch; no preview"
    return
  fi
  delete_branch "pr-$pr"
  exists=$(branch_exists "$branch")
  if [[ "$exists" == no ]]; then
    aws amplify create-branch --app-id "$app" --branch-name "$branch" \
      --stage PULL_REQUEST --enable-auto-build --no-enable-pull-request-preview >/dev/null
    echo "Created Amplify branch $branch"
  fi
  job=$(aws amplify start-job --app-id "$app" --branch-name "$branch" --job-type RELEASE \
    --query jobSummary.jobId --output text)
  display=$(aws amplify get-branch --app-id "$app" --branch-name "$branch" --query branch.displayName --output text)
  domain=$(aws amplify get-app --app-id "$app" --query app.defaultDomain --output text)
  echo "Started build $job for $branch"
  upsert_comment "$pr" "**Preview:** https://$display.$domain

Amplify rebuilds it on every push to \`$branch\` (build $job is running now). It is removed when this PR is closed or converted to draft, and comes back when the PR is marked ready for review."
}

remove() {
  local pr="$1" branch="$2" comment="${3:-}"
  delete_branch "pr-$pr"
  if [[ "$branch" != main ]]; then
    delete_branch "$branch"
  fi
  if [[ -n "$comment" ]]; then
    upsert_comment "$pr" "$comment"
  fi
}

sweep() {
  local pr branch draft
  gh pr list -R "$repo" --state open --limit 500 --json number,headRefName,isDraft,isCrossRepository \
    --jq '.[] | select(.isCrossRepository | not) | "\(.number)\t\(.headRefName)\t\(.isDraft)"' |
    while IFS=$'\t' read -r pr branch draft; do
      echo "PR #$pr ($branch, draft=$draft)"
      if [[ "$draft" == true ]]; then
        remove "$pr" "$branch"
      else
        ensure "$pr" "$branch"
      fi
    done
}

case "${1:-}" in
  ensure) ensure "$2" "$3" ;;
  remove) remove "$2" "$3" "${4:-}" ;;
  sweep) sweep ;;
  *)
    echo "usage: $0 ensure|remove <pr-number> <head-branch> [comment] | sweep" >&2
    exit 2
    ;;
esac
