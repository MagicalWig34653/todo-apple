// Safari runs this in the shared page and hands the result to the share extension.
var ShareSelection = function () {};
ShareSelection.prototype = {
    run: function (parameters) {
        parameters.completionFunction({
            title: document.title,
            url: document.URL,
            selection: window.getSelection().toString()
        });
    }
};
var ExtensionPreprocessingJS = new ShareSelection();
