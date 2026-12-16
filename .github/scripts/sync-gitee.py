#!/usr/bin/env python3
"""Upload the current tag's GitHub release assets to the Gitee mirror."""
import http.client
import json
import os
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request
import uuid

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
    url = f'https://api.github.com/repos/{GITHUB_REPO}/releases/tags/{urllib.parse.quote(TAG)}'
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


def get_or_create_release(github):
    path = f'/releases/tags/{urllib.parse.quote(TAG)}'
    status, payload = gitee_request('GET', path)
    if status == 200 and isinstance(payload, dict):
        return payload
    # Gitee returns HTTP 200 with a JSON null body when the tag has no release.
    if status != 404 and not (status == 200 and payload is None):
        fail(f'query Gitee release {TAG} failed ({status}): {payload}')

    status, payload = gitee_request(
        'POST',
        '/releases',
        {
            'tag_name': TAG,
            'name': github.get('name') or TAG,
            'body': github.get('body') or '',
            'prerelease': bool(github.get('prerelease')),
            'target_commitish': 'main',
        },
    )
    if status not in (200, 201) or not isinstance(payload, dict):
        fail(f'create Gitee release {TAG} failed ({status}): {payload}')
    print(f'Created Gitee release {TAG} (id={payload.get("id")})', flush=True)
    return payload


def download(url, dest):
    request = urllib.request.Request(
        url,
        headers={
            'User-Agent': 'gqek-proxy-gitee-sync',
            'Accept': 'application/octet-stream',
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=300) as response:
            with open(dest, 'wb') as handle:
                while True:
                    chunk = response.read(1024 * 1024)
                    if not chunk:
                        break
                    handle.write(chunk)
    except urllib.error.HTTPError as error:
        raise RuntimeError(f'download failed ({error.code})')


def upload(release_id, path, name):
    boundary = uuid.uuid4().hex
    prelude = (
        f'--{boundary}\r\n'
        'Content-Disposition: form-data; name="access_token"\r\n\r\n'
        f'{GITEE_TOKEN}\r\n'
        f'--{boundary}\r\n'
        'Content-Disposition: form-data; name="file"; '
        f'filename="{name}"\r\n'
        'Content-Type: application/octet-stream\r\n\r\n'
    ).encode()
    epilogue = f'\r\n--{boundary}--\r\n'.encode()
    file_size = os.path.getsize(path)
    connection = http.client.HTTPSConnection('gitee.com', timeout=900)
    try:
        connection.putrequest(
            'POST',
            f'/api/v5/repos/{GITEE_OWNER}/{GITEE_REPO}/releases/'
            f'{release_id}/attach_files',
        )
        connection.putheader(
            'Content-Type',
            f'multipart/form-data; boundary={boundary}',
        )
        connection.putheader(
            'Content-Length',
            str(len(prelude) + file_size + len(epilogue)),
        )
        connection.endheaders()
        connection.send(prelude)
        with open(path, 'rb') as handle:
            while True:
                chunk = handle.read(1024 * 1024)
                if not chunk:
                    break
                connection.send(chunk)
        connection.send(epilogue)
        response = connection.getresponse()
        status = response.status
        raw = response.read()
    finally:
        connection.close()

    try:
        payload = json.loads(raw) if raw else None
    except Exception:
        payload = raw.decode('utf-8', 'replace')
    if status not in (200, 201) or not isinstance(payload, dict):
        raise RuntimeError(f'upload failed ({status}): {payload}')


def main():
    if not TAG:
        fail('TAG is required')
    if not GITEE_TOKEN:
        fail('GITEE_TOKEN is required')
    github = github_release()
    gitee = get_or_create_release(github)
    # Prerelease releases are mirrored without attachments.
    if github.get('prerelease'):
        print(f'Prerelease {TAG} mirrored without assets', flush=True)
        return
    release_id = gitee.get('id')
    if not release_id:
        fail(f'Gitee release {TAG} has no id')
    existing = {
        asset.get('name')
        for asset in gitee.get('assets', [])
        if isinstance(asset, dict)
    }
    for asset in github.get('assets', []):
        if asset.get('state', 'uploaded') != 'uploaded':
            continue
        name = asset.get('name', '')
        if not name or name in existing:
            continue
        url = asset.get('browser_download_url', '')
        if not url:
            fail(f'no download url for {name}')
        handle, temp_path = tempfile.mkstemp(prefix='gqek-', suffix=f'-{name}')
        os.close(handle)
        try:
            print(f'Uploading {name}...', flush=True)
            download(url, temp_path)
            upload(release_id, temp_path, name)
            print(f'Uploaded {name}', flush=True)
        except Exception as error:
            fail(f'{name}: {error}')
        finally:
            if os.path.exists(temp_path):
                os.remove(temp_path)
    print('Gitee sync complete', flush=True)


if __name__ == '__main__':
    main()
