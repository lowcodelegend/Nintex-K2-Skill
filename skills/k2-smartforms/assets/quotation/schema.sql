CREATE SCHEMA QLX AUTHORIZATION dbo;
GO
CREATE TABLE QLX.Family (FamilyCode nvarchar(20) PRIMARY KEY, FamilyName nvarchar(40) NOT NULL UNIQUE);
CREATE TABLE QLX.Item (ItemCode nvarchar(20) PRIMARY KEY, FamilyCode nvarchar(20) NOT NULL REFERENCES QLX.Family, ItemName nvarchar(60) NOT NULL, UNIQUE(FamilyCode,ItemCode));
CREATE TABLE QLX.Variant (
 VariantCode nvarchar(20) PRIMARY KEY, ItemCode nvarchar(20) NOT NULL REFERENCES QLX.Item(ItemCode),
 VariantName nvarchar(60) NOT NULL, UNIQUE(ItemCode,VariantCode));
CREATE TABLE QLX.Quotation (
 VariantCode nvarchar(20) NOT NULL, FOREIGN KEY(ItemCode,VariantCode) REFERENCES QLX.Variant(ItemCode,VariantCode),
 QuoteId int IDENTITY PRIMARY KEY, FamilyCode nvarchar(20) NOT NULL, ItemCode nvarchar(20) NOT NULL,
 Units int NOT NULL CHECK(Units BETWEEN 1 AND 10000),
 UnitCost decimal(12,2) NOT NULL CHECK(UnitCost>0),
 DeliverySite nvarchar(80) NULL, DeliveryNote nvarchar(200) NULL,
 CONSTRAINT CK_Delivery CHECK(FamilyCode<>N'Mobile' OR NULLIF(LTRIM(RTRIM(DeliverySite)),N'') IS NOT NULL),
 FOREIGN KEY (FamilyCode,ItemCode) REFERENCES QLX.Item(FamilyCode,ItemCode)
);
INSERT QLX.Family VALUES('Desk','Desk equipment'),('Mobile','Mobile devices'),('Other','Unavailable');
INSERT QLX.Item VALUES('Chair','Desk','Office chair'),('Stand','Desk','Monitor stand'),('Phone','Mobile','Work phone'),('Tablet','Mobile','Tablet computer');
INSERT QLX.Variant VALUES('Mesh','Chair','Mesh back'),('Fixed','Stand','Fixed height'),('Adjust','Stand','Adjustable height'),
 ('Wifi','Tablet','Wi-Fi only'),('LTE','Tablet','Mobile broadband'),('Dual','Phone','Dual SIM');
GO
CREATE OR ALTER VIEW QLX.QuotedTotals AS
SELECT QuoteId,FamilyCode,ItemCode,VariantCode,Units,UnitCost,CAST(Units*UnitCost AS decimal(18,2)) AS Total FROM QLX.Quotation;
GO
