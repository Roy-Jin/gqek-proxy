#!/usr/bin/env python3
"""Mirror the current tag's GitHub release metadata to the Gitee mirror.

Only the release entry (name, notes, prerelease flag) is synced; release
attachments are uploaded manually and are not touched here.
"""
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request

GITHUB_REPO = os.environ.get('GITHUB_REPOSITORY', 'Roy-Jin/gqek-proxy')
GITEE_OWNER = os.environ.get('GITEE_OWNER', 'roy-jin')
GITEE_REPO = os.environ.get('GITEE_REPO', 'gqek-proxy')
TAG = os.environ.get('TAG', '')
GITEE_TOKEN = os.environ.get('GITEE_TOKEN', '')
GITHUB_TOKEN = os.environ.get('GITHUB_TOKEN', '')
GITEE_API = f'https://gitee.com/api/v5/repos/{GITEE_OWNER}/{GITEE_REPO}'


def fail(message):
    print(f'error: {message}', file=sys.stderr)
    sys.exit(1)


def github_release():
    url = (
        f'https://api.github.com/repos/{GITHUB_REPO}/releases/tags/'
        f'{urllib.parse.quote(TAG)}'
    )
    request = urllib.request.Request(
        url,
        headers={
            'Accept': 'application/vnd.github+json',
            'Authorization': f'Bearer {GITHUB_TOKEN}',
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            return json.loads(response.read())
    except urllib.error.HTTPError as error:
        fail(f'fetch GitHub release {TAG} failed ({error.code})')
    except urllib.error.URLError as error:
        fail(f'fetch GitHub release {TAG} failed: {error.reason}')


def gitee_request(method, path, form=None, timeout=120):
    url = f'{GITEE_API}{path}'
    url += ('&' if '?' in path else '?') + urllib.parse.urlencode(
        {'access_token': GITEE_TOKEN},
    )
    data = None
    headers = {}
    if form is not None:
        data = urllib.parse.urlencode(form).encode()
        headers['Content-Type'] = 'application/x-www-form-urlencoded'
    request = urllib.request.Request(
        url,
        data=data,
        headers=headers,
        method=method,
    )
    try:
        with urllib.request.urlopen(request, timeout=timeout) as response:
            raw = response.read()
            return response.status, json.loads(raw) if raw else None
    except urllib.error.HTTPError as error:
        raw = error.read()
        try:
            payload = json.loads(raw)
        except Exception:
            payload = raw.decode('utf-8', 'replace')
        return error.code, payload


def release_fields(github):
    return {
        'tag_name': TAG,
        'name': github.get('name') or TAG,
        'body': github.get('body') or '',
        'prerelease': bool(github.get('prerelease')),
    }


def main():
    if not TAG:
        fail('TAG is required')
    if not GITEE_TOKEN:
        fail('GITEE_TOKEN is required')
    github = github_release()
    fields = release_fields(github)

    status, payload = gitee_request(
        'GET',
        f'/releases/tags/{urllib.parse.quote(TAG)}',
    )
    # Gitee returns HTTP 200 with a JSON null body when the tag has no release.
    if status == 200 and isinstance(payload, dict) and payload.get('id'):
        release_id = payload['id']
        update_status, update_payload = gitee_request(
            'PATCH',
            f'/releases/{release_id}',
            fields,
        )
        if update_status not in (200, 201):
            print(
                f'warning: update Gitee release {TAG} failed '
                f'({update_status}): {update_payload}',
                flush=True,
            )
        else:
            print(f'Updated Gitee release {TAG} (id={release_id})', flush=True)
        return

    if status != 404 and not (status == 200 and payload is None):
        fail(f'query Gitee release {TAG} failed ({status}): {payload}')

    status, payload = gitee_request(
        'POST',
        '/releases',
        {
            **fields,
            'target_commitish': 'main',
        },
    )
    if status not in (200, 201) or not isinstance(payload, dict):
        fail(f'create Gitee release {TAG} failed ({status}): {payload}')
    print(f'Created Gitee release {TAG} (id={payload.get("id")})', flush=True)


if __name__ == '__main__':
    main()
