// Runs at the CloudFront edge on every request, before the cache.
// 1. www.<domain> -> 301 to the apex
// 2. /blog/ -> /blog/index.html and /blog -> /blog/index.html,
//    because S3 behind OAC has no "index document" for subfolders
function handler(event) {
  var request = event.request;
  var host = request.headers.host ? request.headers.host.value : "";

  if (host === "www.${domain}") {
    return {
      statusCode: 301,
      statusDescription: "Moved Permanently",
      headers: { location: { value: "https://${domain}" + request.uri } },
    };
  }

  var uri = request.uri;
  if (uri.endsWith("/")) {
    request.uri = uri + "index.html";
  } else if (uri.split("/").pop().indexOf(".") === -1) {
    request.uri = uri + "/index.html";
  }

  return request;
}
